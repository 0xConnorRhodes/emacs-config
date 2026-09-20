;;; chat-with-file.el --- Local, file-focused agent chat (pi RPC) -*- lexical-binding: t; -*-
;;;
;;; A Cursor/Copilot-style side panel for Emacs: chat with a local coding
;;; agent about the file in the buffer that launched it, and watch the agent
;;; edit that file in place.
;;;
;;; This reuses the *agent-messenger* UX pattern (read-only transcript above an
;;; editable prompt, streaming reply, tool badges, clickable paths) and the
;;; *agent-context* primitive (one folder per agent under
;;; `me-chat-with-file-agent-root', carrying AGENTS.md + messenger.json), but
;;; the transport is fully LOCAL:
;;;
;;;   buffer file path
;;;        │
;;;        ▼
;;;   Emacs spawns  `pi --mode rpc --name <agent> --approve`  (cwd = agent folder)
;;;        │  JSON-lines over stdin/stdout (see pi's docs/rpc.md)
;;;        ▼
;;;   prompt / tool / delta / agent_settled events  ──►  rendered live
;;;
;;; Nothing is sent to the remote agent-messenger service or to CouchDB. The
;;; agent runs on the same machine as Emacs, so it edits the very file the
;;; user has open. Agent context folders are read straight off the local
;;; filesystem (a clone of the forge `agent_folders' on whatever host this
;;; runs on — mainframe, the traveller, …).
;;;
;;; Entry points:
;;;   M-x me/chat-with-file   (or `execute-extended-command'; here bound to M-k)
;;;   SPC a f                 (meow leader: a = agent, f = file)
;;;
;;; In a chat buffer (`chat-with-file-thread-mode'):
;;;   C-c C-c  send the prompt      C-c C-k  abort the current turn
;;;   C-c C-n  new conversation     C-c C-r  force-sync the target
;;;   M-p / M-n  input history
;;;
;;; Narrowed buffers (e.g. `org-narrow-to-subtree', or an indirect buffer
;;; narrowed to a tree) run in subtree mode: the narrowed text is extracted
;;; to a scratch file, the agent edits only that scratch file, and a poll
;;; timer splices its edits back into the original narrowed region while the
;;; agent works — so live edits show up inside the narrowed view.
;;;
;;; Locality note: only the `pi' harness is driven locally today (the reference
;;; RPC adapter). The configured harness is read from the agent folder's
;;; `messenger.json'; anything other than `pi' is refused with a clear message
;;; so a misconfigured agent fails loudly instead of silently.

(require 'subr-x)
(require 'json)
(require 'button)

(declare-function meow-leader-define-key "meow-helpers")
(defvar meow-mode-state-list)

;;; --- config --------------------------------------------------------------

(defgroup me-chat-with-file nil
  "Local, file-focused agent chat (drives a local pi RPC subprocess)."
  :group 'tools)

(defcustom me-chat-with-file-agent "chat-with-file"
  "Name of the agent folder (under `me-chat-with-file-agent-root') to use as
the agent context for chat-with-file. The folder's AGENTS.md/skills are the
agent's instructions and its `messenger.json' selects the harness."
  :type 'string
  :group 'me-chat-with-file)

(defcustom me-chat-with-file-agent-root
  (expand-file-name "~/agents")
  "Root dir of agent folders, looked up on the LOCAL filesystem. Defaults to
`~/agents' — the same clone the agent-messenger client resolves — so this
works unchanged on any host that has the agent_folders checked out
(mainframe, traveller, …)."
  :type 'directory
  :group 'me-chat-with-file)

(defcustom me-chat-with-file-pi-bin "pi"
  "Override the `pi' executable if it is not on PATH."
  :type 'string
  :group 'me-chat-with-file)

(defcustom me-chat-with-file-model nil
  "Optional `--model' pattern passed to the local pi session (e.g.
\"anthropic/claude-sonnet-4-5\"). Nil lets pi pick its configured default."
  :type '(choice (const :tag "Pi default" nil) string)
  :group 'me-chat-with-file)

(defcustom me-chat-with-file-timeout 120
  "Seconds of silence from the agent before a turn is force-settled.
A watchdog is armed when a turn begins and rearmed on every streamed event
\(text/thinking/tool). If the agent produces nothing for this long — e.g. the
underlying pi model request stalls on a wedged network connection with no
timeout of its own — the turn is aborted and settled with an error so the
panel never hangs at `generating…' forever. Nil disables the watchdog."
  :type '(choice (const :tag "No timeout" nil) integer)
  :group 'me-chat-with-file)

;;; --- buffer-local state --------------------------------------------------
;;
;; Declared with `defvar-local' so the byte-compiler knows about them; the
;; mode body `setq-local's them per buffer.

(defvar-local me/cwf--agent nil
  "Agent name for this chat buffer.")

(defvar-local me/cwf--cwd nil
  "Absolute path of the agent folder used as the pi process cwd.")

(defvar-local me/cwf--file nil
  "Absolute path of the file this chat is about (captured at launch).
In narrow mode this is the scratch file, not the real file (see
`me/cwf--origin').")

(defvar-local me/cwf--origin nil
  "Real file behind a narrowed-region chat, nil in whole-file mode.
When set, `me/cwf--file' is a scratch file holding just the narrowed text
and edits are spliced back into `me/cwf--target-buf'.")

(defvar-local me/cwf--target-buf nil
  "Buffer whose narrowed region is being edited (narrow mode).")

(defvar-local me/cwf--rstart nil
  "Marker at the region start in `me/cwf--target-buf' (narrow mode).")

(defvar-local me/cwf--rend nil
  "Marker at the region end in `me/cwf--target-buf' (narrow mode).")

(defvar-local me/cwf--last-splice nil
  "Region text as last written to / spliced from the scratch file.
Lets sync skip no-ops and detect Emacs-side edits between splices.")

(defvar-local me/cwf--sync-timer nil
  "Poll timer pushing scratch-file edits into the region (narrow mode).")

(defvar-local me/cwf--proc nil
  "The local pi RPC process, or nil.")

(defvar-local me/cwf--started nil
  "Non-nil once `new_session' has succeeded on the current process.")

(defvar-local me/cwf--next-id 1
  "Next JSON-RPC command id for this process.")

(defvar-local me/cwf--pending nil
  "Alist of (id . callback) awaiting a pi response.")

(defvar-local me/cwf--inbuf ""
  "Unflushed stdout from the pi process awaiting a complete line.")

(defvar-local me/cwf--prompt-marker nil
  "Marker at the start of the editable prompt region.
`[point-min, marker)' is the read-only transcript; `[marker, point-max)' is
the freely-editable prompt. Streaming assistant text is inserted just before
this marker (so it joins the transcript above the prompt).")

(defvar-local me/cwf--generating nil
  "Whether an agent turn is in flight.")

(defvar-local me/cwf--watchdog nil
  "Timer that force-settles a silent turn (see `me-chat-with-file-timeout').")

(defvar-local me/cwf--messages nil
  "Chronological list of finalized message alists ({role,text,tools?}).")

(defvar-local me/cwf--acc-text nil
  "Accumulated assistant text deltas for the current turn.")

(defvar-local me/cwf--acc-tools nil
  "Accumulated tool badges for the current turn.")

(defvar-local me/cwf--context-injected nil
  "Non-nil once the target-file path preamble has been sent this conversation.")

(defvar-local me/cwf--input-history nil
  "Sent prompts, newest first.")

(defvar-local me/cwf--hist-index 0
  "Current position in `me/cwf--input-history' (0 = new prompt).")

;;; --- config helpers ------------------------------------------------------

(defun me/cwf--agent-dir ()
  "Absolute path of the configured agent folder (from the defcustoms)."
  (expand-file-name me-chat-with-file-agent
                    me-chat-with-file-agent-root))

(defun me/cwf--configured-harness ()
  "Harness named in the agent folder's `messenger.json' (default `pi')."
  (let ((cfg (expand-file-name "messenger.json" (me/cwf--agent-dir))))
    (if (file-exists-p cfg)
        (let ((data (condition-case nil
                        (let ((json-object-type 'alist))
                          (json-read-from-string
                           (with-temp-buffer
                             (insert-file-contents cfg)
                             (buffer-string))))
                      (error nil))))
          (or (and (consp data) (alist-get 'harness data)) "pi"))
      "pi")))

(defun me/cwf--check-harness ()
  "Refuse anything but the locally-drivable `pi' harness, loudly."
  (let ((h (me/cwf--configured-harness)))
    (unless (string= h "pi")
      (user-error
       (concat "chat-with-file drives the `pi' harness locally, but agent `%s' "
               "is configured for `%s'. Set \"harness\": \"pi\" in %s/messenger.json")
       me-chat-with-file-agent h (me/cwf--agent-dir)))))

;;; --- local pi RPC process ------------------------------------------------

(defun me/cwf--start-process ()
  "Spawn `pi --mode rpc' for this chat buffer (cwd = agent folder)."
  (let* ((args (append (list me-chat-with-file-pi-bin "--mode" "rpc"
                            "--name" (or me/cwf--agent "chat-with-file")
                            "--approve")
                       (when me-chat-with-file-model
                         (list "--model" me-chat-with-file-model))))
         ;; Ensure the local bin (where pi lives) is on the subprocess PATH.
         (process-environment
          (cons (concat "PATH="
                        (expand-file-name "~/.local/bin")
                        path-separator
                        (or (getenv "PATH") ""))
                process-environment)))
    ;; `make-process' has no :cwd; it spawns in `default-directory'.
    (let ((default-directory (file-name-as-directory me/cwf--cwd))
          (proc (make-process
                 :name (format "chat-with-file-%s" me/cwf--agent)
                 :buffer (get-buffer-create " *chat-with-file stderr*")
                 :command args
                 :connection-type 'pipe
                 :filter #'me/cwf--filter
                 :sentinel #'me/cwf--sentinel
                 :noquery t
                 :file-handler nil)))
      (set-process-coding-system proc 'utf-8 'utf-8)
      (set-process-query-on-exit-flag proc nil)
      (process-put proc 'cwf-chat-buffer (current-buffer))
      (setq me/cwf--proc proc
            me/cwf--started nil
            me/cwf--next-id 1
            me/cwf--pending nil
            me/cwf--inbuf ""))))

(defun me/cwf--command (cmd cb)
  "Send CMD (an alist) to the pi process; call CB with the response alist.
Responses are matched back by `id' in `me/cwf--dispatch'."
  (unless (and me/cwf--proc (process-live-p me/cwf--proc))
    (error "chat-with-file: pi process is not running"))
  (let ((id me/cwf--next-id))
    (setq me/cwf--next-id (1+ id))
    (push (cons id cb) me/cwf--pending)
    (let ((line (concat (json-encode (append cmd (list (cons "id" id)))) "\n")))
      (process-send-string me/cwf--proc line))))

(defun me/cwf--ensure-started (then)
  "Start the process + open a fresh session, then call THEN.
Idempotent: once started for this process, just calls THEN."
  (if me/cwf--started
      (funcall then)
    (unless (and me/cwf--proc (process-live-p me/cwf--proc))
      (me/cwf--start-process))
    (me/cwf--command '(("type" . "new_session"))
      (lambda (resp)
        (if (alist-get 'success resp)
            (progn (setq me/cwf--started t) (funcall then))
          (message "chat-with-file: new_session failed: %s"
                   (or (alist-get 'error resp) "unknown")))))))

(defun me/cwf--filter (proc string)
  "Accumulate stdout and dispatch every complete JSON line."
  (let ((chat-buf (process-get proc 'cwf-chat-buffer)))
    (when (buffer-live-p chat-buf)
      (with-current-buffer chat-buf
        (setq me/cwf--inbuf (concat me/cwf--inbuf string))
        (me/cwf--drain-input)))))

(defun me/cwf--drain-input ()
  "Parse and dispatch every complete newline-terminated line in `me/cwf--inbuf'."
  (while (string-match "\n" me/cwf--inbuf)
    (let ((line (substring me/cwf--inbuf 0 (match-beginning 0))))
      (setq me/cwf--inbuf (substring me/cwf--inbuf (match-end 0)))
      (setq line (string-trim-right line "\r"))
      (unless (string-empty-p line)
        (condition-case err
            (let ((msg (let ((json-object-type 'alist)
                             (json-array-type 'list)
                             (json-false nil)
                             (json-null nil))
                         (json-read-from-string line))))
              (when (consp msg)
                (me/cwf--dispatch msg)))
          (error
           (message "chat-with-file: unparseable stdout: %S" err)))))))

(defun me/cwf--dispatch (msg)
  "Route one decoded pi message: response -> its awaiter; else -> event handler.
pi's JSONL values are strings, so compare with `equal' (NOT `eq' on symbols)."
  (let ((type (alist-get 'type msg)))
    (if (equal type "response")
        (let* ((id (alist-get 'id msg))
               (cb (alist-get id me/cwf--pending)))
          (setq me/cwf--pending (assq-delete-all id me/cwf--pending))
          (when cb (funcall cb msg)))
      (me/cwf--on-event msg type))))

(defun me/cwf--on-event (msg type)
  "Handle one streamed pi agent event."
  ;; Any event is a sign of life: push the silence deadline back.
  (when me/cwf--generating (me/cwf--watchdog-arm))
  (pcase type
    ("message_update"
     (let* ((ev (alist-get 'assistantMessageEvent msg))
            (dt (alist-get 'type ev)))
       (cond
        ((equal dt "text_delta")
         (let ((d (alist-get 'delta ev))) (when d (me/cwf--stream-text d))))
        ((equal dt "thinking_delta")
         (let ((d (alist-get 'delta ev))) (when d (me/cwf--stream-thinking d)))))))
    ("tool_execution_start"
     (let ((name (alist-get 'toolName msg)))
       (when (and name (not (string-empty-p name)))
         (me/cwf--stream-tool name))))
    ("agent_settled" (me/cwf--settle))
    ("extension_error"
     (me/cwf--stream-error (or (alist-get 'error msg) "extension error")))
    (_ nil)))

(defun me/cwf--sentinel (proc event)
  "Notice process exit; settle an in-flight turn with an EOF marker."
  (let ((chat-buf (process-get proc 'cwf-chat-buffer)))
    (when (buffer-live-p chat-buf)
      (with-current-buffer chat-buf
        (when (string-match-p "\\`deleted\\|finished\\|exited\\|failed" event)
          (setq me/cwf--proc nil me/cwf--started nil)
          (when me/cwf--generating
            (me/cwf--stream-error (format "process ended (%s)"
                                          (string-trim event)))
            (me/cwf--settle))
          (me/cwf--update-header)
          (message "chat-with-file: pi %s" (string-trim event)))))))

;;; --- generation watchdog -------------------------------------------------
;;
;; pi's model request has no client-side timeout, so a wedged upstream
;; connection (request sent, nothing coming back) leaves pi blocked on the
;; socket and Emacs blocked on pi — the panel sits at `generating…' forever
;; with no `agent_settled' ever arriving. This watchdog bounds that: armed
;; when a turn begins, rearmed on every streamed event, and if it ever fires
;; it aborts pi (best-effort) and settles the turn with an error.

(defun me/cwf--watchdog-cancel ()
  "Cancel the generation watchdog timer if armed."
  (when me/cwf--watchdog
    (cancel-timer me/cwf--watchdog)
    (setq me/cwf--watchdog nil)))

(defun me/cwf--watchdog-arm ()
  "(Re)arm the generation watchdog for the current chat buffer.
No-op when `me-chat-with-file-timeout' is nil or no turn is in flight."
  (me/cwf--watchdog-cancel)
  (when (and me-chat-with-file-timeout me/cwf--generating)
    (let ((buf (current-buffer)))
      (setq me/cwf--watchdog
            (run-at-time me-chat-with-file-timeout nil
                         #'me/cwf--watchdog-fire buf)))))

(defun me/cwf--watchdog-fire (buf)
  "Force-settle a silent turn in BUF: surface a timeout, abort pi, settle."
  (when (buffer-live-p buf)
    (with-current-buffer buf
      (setq me/cwf--watchdog nil)
      (when me/cwf--generating
        (when (and me/cwf--proc (process-live-p me/cwf--proc))
          (ignore-errors
            (me/cwf--command '(("type" . "abort")) (lambda (_)))))
        (me/cwf--stream-error
         (format "no response for %ss — turn timed out (agent/network stalled)"
                 me-chat-with-file-timeout))
        (me/cwf--settle)))))

;;; --- streaming render ----------------------------------------------------
;;
;; We do NOT splice streamed deltas into a live region. Each event just
;; mutates `me/cwf--acc-text'/`--acc-tools' and calls `me/cwf--render', which
;; redraws the whole buffer from `me/cwf--messages' PLUS the in-flight turn
;; (rendered as a normal assistant message: text, then tool badges). This is
;; exactly how `me/agent-messenger--render' works — transcript = pure function
;; of state — so the local buffer ends up byte-identical to the remote
;; agent-messenger thread: same user/agent colors, same "  🔧 tool" badges, no
;; inline reasoning (the header's "generating…" is the indicator), and none of
;; the marker-insertion-order pitfalls that streaming into a fixed marker
;; caused (see learnings/marker-insertion-type-reverses-streamed-text.md).

(defun me/cwf--stream-text (delta)
  "Accumulate a text DELTA for the in-flight turn and re-render."
  (setq me/cwf--acc-text (concat me/cwf--acc-text delta))
  (me/cwf--render))

(defun me/cwf--stream-thinking (_delta)
  "Drop thinking/reasoning deltas.
agent-messenger shows only the final assistant text + tool badges; its
header-line generating marker is the reasoning indicator. Match that and
keep reasoning out of the body."
  nil)

(defun me/cwf--stream-tool (name)
  "Record a tool call NAME for the in-flight turn and re-render."
  (push (list (cons 'name name)) me/cwf--acc-tools)
  (me/cwf--render))

(defun me/cwf--stream-error (msg)
  "Surface MSG as part of the in-flight assistant text and re-render."
  (setq me/cwf--acc-text
        (concat (or me/cwf--acc-text "")
                (propertize (format "\n[error: %s]\n" msg) 'face 'error)))
  (me/cwf--render))

(defun me/cwf--settle ()
  "Finalize the in-flight turn into `me/cwf--messages', then re-render + revert."
  ;; `nreverse' is safe here: acc-tools is discarded (reset to nil below).
  (let ((text (string-trim (or me/cwf--acc-text "")))
        (tools (nreverse me/cwf--acc-tools)))
    (when (or (not (string-empty-p text)) tools)
      (let ((msg (list (cons 'role "assistant") (cons 'text text))))
        (when tools (nconc msg (list (cons 'tools tools))))
        (setq me/cwf--messages (append me/cwf--messages (list msg))))))
  (setq me/cwf--acc-text nil
        me/cwf--acc-tools nil
        me/cwf--generating nil)
  (me/cwf--watchdog-cancel)
  (me/cwf--sync-cancel)
  (me/cwf--render)
  (me/cwf--revert-file))

(defun me/cwf--poke-windows ()
  "Scroll every window showing this buffer to the bottom (follow live output)."
  (dolist (w (get-buffer-window-list nil nil t))
    (set-window-point w (point-max))))

(defun me/cwf--protect-transcript ()
  "Mark `[point-min,prompt-marker)' read-only; keep the prompt editable.
Must run under `inhibit-read-only': the second `put-text-property' touches
the text the first one just made read-only (setting rear-nonsticky on the
boundary char), so without it this very function would signal
\='Text is read-only\='."
  (let ((inhibit-read-only t)
        (pm (marker-position me/cwf--prompt-marker)))
    (when (> pm (point-min))
      (put-text-property (point-min) pm 'read-only t)
      ;; Rear-nonsticky on the boundary char so prompt text inserted right
      ;; after it does NOT inherit read-only.
      (put-text-property (1- pm) pm 'rear-nonsticky t))
    (when (< pm (point-max))
      (put-text-property pm (point-max) 'read-only nil))))

;;; --- send / abort / new --------------------------------------------------

(defun me/cwf--compose-first (text)
  "Prepend the target-file preamble to the first message of a conversation."
  (concat
   (if me/cwf--origin
       (format (concat "We are working on a single narrowed section of:\n  %s\n"
                       "That section lives alone in this scratch file:\n  %s\n"
                       "Edit the scratch file in place — it IS the section.\n"
                       "Do not edit %s; scratch edits are spliced back into my\n"
                       "buffer automatically. Reply concisely.\n")
               me/cwf--origin me/cwf--file me/cwf--origin)
     (format "We are working on the file at this absolute path:\n  %s\n"
             me/cwf--file))
   "Read it with your tools to see its current contents, and edit it in place when I ask. Reply concisely.\n"
   "\n---\n\n"
   text))

(defun me/cwf--begin-turn (user-text)
  "On prompt-accept: record the user msg, clear the prompt, open the live line."
  (setq me/cwf--context-injected t)
  (unless (and me/cwf--input-history
               (string= (car me/cwf--input-history) user-text))
    (push user-text me/cwf--input-history))
  (setq me/cwf--hist-index 0)
  (setq me/cwf--messages
        (append me/cwf--messages
                (list (list (cons 'role "user") (cons 'text user-text)))))
  (setq me/cwf--generating t
        me/cwf--acc-text nil
        me/cwf--acc-tools nil)
  ;; Live sync: push agent edits of the scratch file into the narrowed
  ;; region while the turn runs (no-op in whole-file mode).
  (me/cwf--sync-arm)
  ;; The prompt text was consumed into `me/cwf--messages'; clear the editable
  ;; region before render so render does not restore it as the next prompt.
  (let ((inhibit-read-only t))
    (delete-region me/cwf--prompt-marker (point-max)))
  ;; Full re-render draws the user message + opens the live assistant turn.
  (me/cwf--render)
  ;; Bound the wait: if the agent goes silent (e.g. a stalled pi model
  ;; request), the watchdog force-settles instead of hanging forever.
  (me/cwf--watchdog-arm))

(defun me/cwf-send ()
  "Send the prompt to the local agent about the target file.
Pending edits in the target buffer are saved first so the agent reads current
content. The file path is injected into the first message of each conversation."
  (interactive)
  (when me/cwf--generating
    (user-error "Already generating — C-c C-k to abort"))
  (let ((text (string-trim
               (buffer-substring-no-properties
                me/cwf--prompt-marker (point-max)))))
    (when (string-empty-p text)
      (user-error "Nothing to send"))
    (me/cwf--save-target)
    (me/cwf--ensure-started
     (lambda ()
       (let ((full (if me/cwf--context-injected
                       text
                     (me/cwf--compose-first text))))
         (me/cwf--command
          `(("type" . "prompt") ("message" . ,full))
          (lambda (resp)
            (if (alist-get 'success resp)
                (me/cwf--begin-turn text)
              (message "chat-with-file: prompt rejected: %s"
                       (or (alist-get 'error resp) "unknown"))))))))))

(defun me/cwf-abort ()
  "Abort the current agent turn (the agent then settles with what it had)."
  (interactive)
  (unless me/cwf--generating (user-error "Not generating"))
  (when (and me/cwf--proc (process-live-p me/cwf--proc))
    (me/cwf--command '(("type" . "abort")) (lambda (_)))))

(defun me/cwf-new-conversation ()
  "File the current conversation and start a fresh agent session."
  (interactive)
  (when (and me/cwf--generating me/cwf--proc (process-live-p me/cwf--proc))
    (me/cwf--command '(("type" . "abort")) (lambda (_))))
  (setq me/cwf--generating nil
        me/cwf--acc-text nil
        me/cwf--acc-tools nil
        me/cwf--messages nil
        me/cwf--context-injected nil)
  (me/cwf--watchdog-cancel)
  (me/cwf--sync-cancel)
  (me/cwf--render)
  (when (and me/cwf--proc (process-live-p me/cwf--proc))
    (me/cwf--command
     '(("type" . "new_session"))
     (lambda (resp)
       (message "chat-with-file: new session %s"
                (if (alist-get 'success resp) "ready" "failed"))))))

;;; --- target-file sync ----------------------------------------------------

(defun me/cwf--save-target ()
  "Make the agent's view current before a turn.
Whole-file mode: save the target buffer if modified so the agent reads
current content. Narrow mode: write the region's current text to the
scratch file — the user's Emacs-side edits win between turns."
  (if me/cwf--origin
      (or (me/cwf--region-to-file)
          (user-error "Narrowed region is no longer accessible; widen and retry"))
    (let ((buf (and me/cwf--file (find-buffer-visiting me/cwf--file))))
      (when (and buf (buffer-modified-p buf))
        (with-current-buffer buf (save-buffer))
        (message "chat-with-file: saved %s before sending"
                 (file-name-nondirectory me/cwf--file))))))

(defun me/cwf--region-to-file ()
  "Write the narrowed region's current text to the scratch file.
Returns non-nil on success. Also refreshes `me/cwf--last-splice'.
The markers are buffer-local to the CHAT buffer — capture them before
`with-current-buffer' switches to the target, where those locals are nil."
  (let ((r1 me/cwf--rstart) (r2 me/cwf--rend))
    (and (buffer-live-p me/cwf--target-buf)
         (marker-position r1)
         (condition-case nil
             (let ((text (with-current-buffer me/cwf--target-buf
                           (buffer-substring-no-properties r1 r2))))
               (with-temp-file me/cwf--file
                 (insert text)
                 ;; Files conventionally end in a newline; the splice
                 ;; direction strips it back off if the region lacks it.
                 (unless (string-suffix-p "\n" text) (insert "\n")))
               (setq me/cwf--last-splice text)
               t)
           (error
            (message "chat-with-file: narrowed region not readable")
            nil)))))

(defun me/cwf--file-to-region (&optional force)
  "Splice scratch-file contents back into the narrowed region (narrow mode).
The region is only replaced while it still equals `me/cwf--last-splice' —
i.e. the user has not edited it in Emacs since the last sync — unless FORCE
\(C-c C-r). Skips silently when unreadable or unchanged.

ponytail: a mid-write partial read of the scratch file can splice truncated
text; the next poll tick (0.5s) or the settle-time sync self-corrects. Swap
for an atomic-rename watch if that flicker ever matters."
  (when (and me/cwf--origin me/cwf--file (file-exists-p me/cwf--file)
             (buffer-live-p me/cwf--target-buf)
             (marker-position me/cwf--rstart))
    (let* ((r1 me/cwf--rstart) (r2 me/cwf--rend)
           ;; Capture the path too: reading `me/cwf--file' inside
           ;; `with-temp-buffer' would get the temp buffer's local (nil).
           (path me/cwf--file)
           (new (with-temp-buffer
                  (insert-file-contents path)
                  (buffer-string))))
      (condition-case nil
          (let ((cur (with-current-buffer me/cwf--target-buf
                       (buffer-substring-no-properties r1 r2))))
            ;; Keep the region's trailing-newline convention: the newline
            ;; separating the subtree's last line from the next heading is
            ;; OUTSIDE the region, so a scratch file ending in one must not
            ;; leak it in (and vice versa).
            (if (string-suffix-p "\n" cur)
                (unless (string-suffix-p "\n" new)
                  (setq new (concat new "\n")))
              (when (string-suffix-p "\n" new)
                (setq new (substring new 0 -1))))
            (unless (string= new cur)
              (if (and (not force)
                       (not (string= cur (or me/cwf--last-splice ""))))
                  (message (concat "chat-with-file: region edited in Emacs "
                                   "— not splicing (C-c C-r to force)"))
                (setq me/cwf--last-splice new)
                (with-current-buffer me/cwf--target-buf
                  (let* ((m1 (marker-position r1))
                         (m2 (marker-position r2))
                         (off (and (>= (point) m1) (<= (point) m2)
                                   (- (point) m1)))
                         (wins (get-buffer-window-list nil nil t))
                         (ws (and wins (window-start (car wins)))))
                    (delete-region m1 m2)
                    (save-excursion (goto-char m1) (insert new))
                    ;; Re-anchor explicitly — marker insertion-type is
                    ;; irrelevant here (see
                    ;; learnings/marker-insertion-type-reverses-streamed-text.md).
                    (set-marker r1 m1)
                    (set-marker r2 (+ m1 (length new)))
                    (when off (goto-char (min (+ m1 off) (point-max))))
                    (dolist (w wins)
                      (set-window-start w ws t)))))))
          (error nil)))))

(defun me/cwf--sync-cancel ()
  "Stop the narrow-mode scratch poll timer."
  (when me/cwf--sync-timer
    (cancel-timer me/cwf--sync-timer)
    (setq me/cwf--sync-timer nil)))

(defun me/cwf--sync-arm ()
  "Poll the scratch file into the narrowed region while the agent works.
Armed on turn start, canceled on settle, so agent edits appear live in the
narrowed buffer. No-op in whole-file mode."
  (me/cwf--sync-cancel)
  (when me/cwf--origin
    (let ((buf (current-buffer)))
      (setq me/cwf--sync-timer
            (run-at-time 0.5 0.5
                         (lambda ()
                           (when (buffer-live-p buf)
                             (with-current-buffer buf
                               (me/cwf--file-to-region)))))))))

(defun me/cwf--revert-file (&optional force)
  "Sync the agent's edits into the target.
Whole-file mode: revert the target buffer (if unmodified) so the user sees
the agent's edits. Narrow mode: splice the scratch file back into the region
\(FORCE overrides Emacs-side region edits, like a forced revert)."
  (if me/cwf--origin
      (me/cwf--file-to-region force)
    (let ((buf (and me/cwf--file (file-exists-p me/cwf--file)
                    (find-buffer-visiting me/cwf--file))))
      (cond
       ((null buf) nil)
       ((buffer-modified-p buf)
        (message
         (concat "chat-with-file: %s has unsaved edits — not auto-reverting "
                 "(C-c C-r to force)")
         (file-name-nondirectory me/cwf--file)))
       (t
        (with-current-buffer buf
          (let ((pt (point)) (ws (window-start)))
            (ignore-errors (revert-buffer :ignore-auto :noconfirm))
            (goto-char (min pt (point-max)))
            (dolist (w (get-buffer-window-list buf nil t))
              (set-window-start w ws t)))))))))

(defun me/cwf-refresh ()
  "Force-sync the agent's edits into the target; re-render the transcript."
  (interactive)
  (me/cwf--revert-file t)
  (unless me/cwf--generating (me/cwf--render)))

;;; --- transcript render ---------------------------------------------------

(defun me/cwf--render ()
  "Rebuild the buffer from `me/cwf--messages' + the in-flight turn.
Mirrors `me/agent-messenger--render' (transcript is a pure function of
state); the in-flight assistant turn is rendered as a normal assistant
message so the live buffer always looks exactly like a settled one."
  (let ((saved (if (marker-position me/cwf--prompt-marker)
                   (buffer-substring-no-properties
                    me/cwf--prompt-marker (point-max))
                 "")))
    (let ((inhibit-read-only t))
      (erase-buffer)
      (insert (propertize
               (format "── %s ──%s\n"
                       (or me/cwf--agent "?")
                       (if me/cwf--generating "  (generating…)" ""))
               'face 'shadow))
      (dolist (m me/cwf--messages) (me/cwf--render-message m))
      ;; Live in-flight assistant turn (text so far, then tool badges),
      ;; rendered exactly like a settled assistant message. `reverse' (not
      ;; `nreverse') so we don't corrupt acc-tools for later pushes.
      (when (and me/cwf--generating
                 (or (and me/cwf--acc-text
                          (not (string-empty-p
                                (string-trim me/cwf--acc-text))))
                     me/cwf--acc-tools))
        (let ((msg (list (cons 'role "assistant")
                         (cons 'text (or me/cwf--acc-text "")))))
          (when me/cwf--acc-tools
            (nconc msg (list (cons 'tools (reverse me/cwf--acc-tools)))))
          (me/cwf--render-message msg)))
      (insert (propertize "\n" 'face 'shadow))
      (set-marker me/cwf--prompt-marker (point))
      (insert saved))
    (me/cwf--protect-transcript)
    (me/cwf--update-header)
    (goto-char (point-max))
    (me/cwf--poke-windows)))

(defun me/cwf--render-message (m)
  "Insert one message alist M into the transcript — the reply text only.
Tool calls and reasoning are intentionally NOT shown (the chat buffer should
contain just the agent's replies); the header-line generating marker is the
only activity indicator. Tool data is still accumulated in `me/cwf--messages'
for any future use."
  (let* ((role (alist-get 'role m))
         (text (or (alist-get 'text m) ""))
         (beg (point))
         (label (pcase role ("user" "you") ("assistant" "agent") (_ "·")))
         (face (pcase role
                 ("user" 'font-lock-builtin-face)
                 ("assistant" 'font-lock-keyword-face)
                 (_ 'shadow))))
    (insert (propertize (concat label ": ") 'face face))
    (insert text "\n")
    (me/cwf--buttonize-paths beg (point))))

(defun me/cwf--update-header ()
  "Refresh the header line from buffer-local state."
  (setq header-line-format
        (concat " " (or me/cwf--agent "?")
                " · file: "
                (or (and me/cwf--origin
                         (format "%s (subtree)"
                                 (file-name-nondirectory me/cwf--origin)))
                    (and me/cwf--file (file-name-nondirectory me/cwf--file))
                    "(none)")
                (if me/cwf--generating " · generating…" "")
                " │ C-c C-c send │ C-c C-k abort │ C-c C-n new │ C-c C-r sync")))

(defun me/cwf--resolve-path (tok)
  "Resolve a path token TOK to an absolute local path, or nil if absent."
  (let ((root (or me/cwf--cwd default-directory)))
    (cond
     ((string-prefix-p "~/" tok) (and (file-exists-p tok) tok))
     ((string-prefix-p "/" tok) (and (file-exists-p tok) tok))
     ((string-prefix-p "--" tok) nil)
     ((string-prefix-p "./" tok)
      (let ((abs (expand-file-name (substring tok 2) root)))
        (and (file-exists-p abs) abs)))
     (t
      (let ((abs (expand-file-name tok root)))
        (and (file-exists-p abs) (file-regular-p abs) abs))))))

(defun me/cwf--open-path (path)
  "Open PATH: `dired' if a directory, else `find-file'."
  (if (file-directory-p path) (dired path) (find-file path)))

(defun me/cwf--buttonize-paths (start end)
  "Make filesystem paths in [START,END) into clickable buttons."
  (save-excursion
    (goto-char start)
    (while (re-search-forward
            "\\(?:~/[^\][:space:,()\"]+\\|/[^\][:space:,()\"]+\\|\\./[^\][:space:,()\"]+\\|[A-Za-z0-9_./-]+\\.[A-Za-z0-9]+\\)"
            end t)
      (let ((tok (match-string-no-properties 0)))
        (unless (string-prefix-p "--" tok)
          (let ((abs (me/cwf--resolve-path tok)))
            (when abs
              (make-button (match-beginning 0) (match-end 0)
                           'action (lambda (_) (me/cwf--open-path abs))
                           'face 'link
                           'help-echo (concat "mouse-2 / RET: open " abs)))))))))

;;; --- input history -------------------------------------------------------

(defun me/cwf--hist-prev ()
  "Replace the prompt with the previous (older) input history entry."
  (interactive)
  (when me/cwf--input-history
    (let ((len (length me/cwf--input-history)))
      (setq me/cwf--hist-index (min (1+ me/cwf--hist-index) len))
      (let ((entry (nth (1- me/cwf--hist-index) me/cwf--input-history)))
        (when entry
          (delete-region me/cwf--prompt-marker (point-max))
          (insert entry))))))

(defun me/cwf--hist-next ()
  "Replace the prompt with the next (newer) input history entry."
  (interactive)
  (when me/cwf--input-history
    (setq me/cwf--hist-index (max (1- me/cwf--hist-index) 0))
    (let ((entry (nth (1- me/cwf--hist-index) me/cwf--input-history)))
      (delete-region me/cwf--prompt-marker (point-max))
      (when entry (insert entry)))))

;;; --- cleanup -------------------------------------------------------------

(defun me/cwf--cleanup ()
  "Stop the pi process (and sync timer, scratch file) when chat dies."
  (me/cwf--watchdog-cancel)
  (me/cwf--sync-cancel)
  (when me/cwf--proc
    (ignore-errors (delete-process me/cwf--proc))
    (setq me/cwf--proc nil))
  (when (and me/cwf--origin me/cwf--file (file-exists-p me/cwf--file))
    (ignore-errors (delete-file me/cwf--file))))

;;; --- mode ----------------------------------------------------------------

(defvar chat-with-file-thread-mode-map
  (let ((m (make-sparse-keymap)))
    (define-key m (kbd "C-c C-c") #'me/cwf-send)
    (define-key m (kbd "C-c C-k") #'me/cwf-abort)
    (define-key m (kbd "C-c C-n") #'me/cwf-new-conversation)
    (define-key m (kbd "C-c C-r") #'me/cwf-refresh)
    (define-key m (kbd "M-p")     #'me/cwf--hist-prev)
    (define-key m (kbd "M-n")     #'me/cwf--hist-next)
    m)
  "Keymap for `chat-with-file-thread-mode'.")

(define-derived-mode chat-with-file-thread-mode text-mode "ChatFile"
  "Local agent chat about the file in the buffer that launched it.
\\{chat-with-file-thread-mode-map}"
  (setq me/cwf--agent nil)
  (setq me/cwf--cwd nil)
  (setq me/cwf--file nil)
  (setq me/cwf--origin nil)
  (setq me/cwf--target-buf nil)
  (setq me/cwf--rstart nil)
  (setq me/cwf--rend nil)
  (setq me/cwf--last-splice nil)
  (setq me/cwf--sync-timer nil)
  (setq me/cwf--proc nil)
  (setq me/cwf--started nil)
  (setq me/cwf--next-id 1)
  (setq me/cwf--pending nil)
  (setq me/cwf--inbuf "")
  ;; nil insertion-type is required so typing in the prompt never relocates
  ;; the marker (`me/cwf-send' reads `[marker,point-max)'). Streaming no longer
  ;; inserts at the marker at all — every event calls `me/cwf--render', which
  ;; redraws from state and re-anchors the marker (see
  ;; learnings/marker-insertion-type-reverses-streamed-text.md).
  (setq me/cwf--prompt-marker (set-marker (make-marker) (point-min)))
  (setq me/cwf--generating nil)
  (setq me/cwf--watchdog nil)
  (setq me/cwf--messages nil)
  (setq me/cwf--acc-text nil)
  (setq me/cwf--acc-tools nil)
  (setq me/cwf--context-injected nil)
  (setq me/cwf--input-history nil)
  (setq me/cwf--hist-index 0)
  (setq buffer-read-only nil)
  (add-hook 'kill-buffer-hook #'me/cwf--cleanup nil t))

;;; --- entry point ---------------------------------------------------------

(defun me/cwf--focus (buf)
  "Show BUF in a new right split (or focus it) and select it."
  (let ((win (or (get-buffer-window buf t)
                 (let ((w (split-window-right)))
                   (set-window-buffer w buf)
                   w))))
    (select-window win)
    (with-current-buffer buf (me/cwf--poke-windows))))

(defun me/cwf--chat-matches-p (buf f src narrowed)
  "Non-nil when chat buffer BUF is already this exact conversation.
Whole-file mode: same file. Narrow mode: same origin file AND same source
buffer AND the markers still sit on its current narrowing (so re-narrowing
to another subtree gets a fresh chat, not a hijacked one)."
  (and (buffer-live-p buf)
       (with-current-buffer buf
         (and (eq major-mode 'chat-with-file-thread-mode)
              (if narrowed
                  (let ((r1 me/cwf--rstart) (r2 me/cwf--rend))
                    (and me/cwf--origin
                         (string= me/cwf--origin f)
                         (eq me/cwf--target-buf src)
                         (buffer-live-p me/cwf--target-buf)
                         (marker-position r1)
                         (with-current-buffer src
                           (and (= (marker-position r1) (point-min))
                                (= (marker-position r2) (point-max))))))
                (and (null me/cwf--origin)
                     (string= (or me/cwf--file "") f)))))))

;;;###autoload
(defun me/chat-with-file (&optional file)
  "Open a local agent chat about FILE (default: the current buffer's file).
Launches a local `pi' agent (the `chat-with-file' agent context) in a right
split; the agent can read and edit the file in place. The path is sent to the
agent with the first message.

From a narrowed buffer (e.g. `org-narrow-to-subtree', or an indirect buffer
narrowed to a tree) the chat runs in subtree mode: the narrowed text goes to
a scratch file, the agent edits only that, and a poll timer splices edits
back into the narrowed region live."
  (interactive)
  (let* ((src (current-buffer))
         ;; Indirect buffers (org-tree-to-indirect-buffer) report no file of
         ;; their own; the base buffer's file is the real target.
         (f (or file
                (buffer-file-name src)
                (buffer-file-name (buffer-base-buffer src))))
         (narrowed (and (not file) f (buffer-narrowed-p))))
    (unless f
      (user-error "No file in current buffer; open a file first"))
    (me/cwf--check-harness)
    (let ((dir (me/cwf--agent-dir)))
      (unless (file-directory-p dir)
        (user-error "Agent folder missing: %s" dir))
      (let* ((base (file-name-nondirectory f))
             (want (format "*chat: %s%s*" base (if narrowed " (subtree)" "")))
             (existing (get-buffer want)))
        (if (and existing (me/cwf--chat-matches-p existing f src narrowed))
            (progn
              ;; Reuse: refresh the scratch from the current region, keep the
              ;; running conversation.
              (when narrowed
                (with-current-buffer existing (me/cwf--region-to-file)))
              (me/cwf--focus existing))
          (let* ((name (if (and existing (buffer-live-p existing))
                           (generate-new-buffer-name want)
                         want))
                 (scratch (when narrowed
                            (make-temp-file
                             (format "cwf-%s-" (file-name-sans-extension base))
                             nil
                             (let ((ext (file-name-extension f)))
                               (and ext (concat "." ext))))))
                 (buf (get-buffer-create name)))
            (with-current-buffer buf
              (unless (eq major-mode 'chat-with-file-thread-mode)
                (chat-with-file-thread-mode))
              (setq me/cwf--agent me-chat-with-file-agent
                    me/cwf--cwd dir
                    me/cwf--file (or scratch f)
                    me/cwf--origin (and narrowed f)
                    me/cwf--target-buf (and narrowed src)
                    me/cwf--last-splice nil)
              (when narrowed
                (let (r1 r2)
                  (with-current-buffer src
                    (setq r1 (copy-marker (point-min))
                          r2 (copy-marker (point-max))))
                  (setq me/cwf--rstart r1
                        me/cwf--rend r2))
                ;; Seed the scratch file (and last-splice) from the region.
                (me/cwf--region-to-file))
              (me/cwf--render))
            (me/cwf--focus buf)))))))

;; meow state: the chat buffer is editable (insert) like the agent-messenger
;; thread; `SPC a f' (leader: a = agent, f = file) opens it.
(with-eval-after-load 'meow
  (add-to-list 'meow-mode-state-list
               '(chat-with-file-thread-mode . insert))
  (meow-leader-define-key '("af" . me/chat-with-file)))

(provide 'chat-with-file)
;;; chat-with-file.el ends here
