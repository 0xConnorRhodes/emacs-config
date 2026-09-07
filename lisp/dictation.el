;;; dictation.el --- Local speech-to-text via parakeet-mlx  -*- lexical-binding: t; -*-

;; Local speech-to-text via parakeet-mlx.  Records from the mic, transcribes
;; with parakeet-mlx, applies a curated set of word replacements, and inserts
;; the result at point.
;;
;; Reuses the canonical mac_dictate pipeline (~/code/example/apps/cli/mac_dictate)
;; in editor mode (--out/--flag) — no Python is duplicated.  Crucially this runs
;; mac_dictate's locked uv.lock, whose numpy<2.5 pin keeps sounddevice's audio
;; buffers non-silent (a fresh resolve to numpy>=2.5 breaks the ABI and yields
;; all-zero captures).  Only the orchestration layer (anchor tokens, async job
;; tracking, insertion) lives here in elisp.
;;
;; Communication with python is purely file-based: emacs launches the helper,
;; stops recording by creating a stop-flag file, and reads the final text from
;; an output file when the process exits.
;;
;; UX:
;;   s-d (toggle) — if idle, a `[✎:N]' anchor token is inserted at the cursor
;;     and recording begins.  If recording, stop; the parakeet model transcribes
;;     in the background and the result REPLACES the anchor when ready.
;;   The anchor is plain buffer text, so you can move it (cut/paste/drag) and the
;;   transcribed text lands wherever the anchor is when transcription finishes.
;;   Delete it and that dictation falls back to the live cursor (with a warning).
;;   Start a new dictation while a previous one transcribes — each is tracked by
;;   its own anchor, so they don't collide.
;;
;;   In a ghostel terminal buffer an anchor can't be used (the PTY owns the
;;   buffer text), so dictation runs without one: when transcription finishes
;;   the result is typed into the terminal via `ghostel-send-string'.
;;   Likewise in the minibuffer (e.g. an org link description prompt) an
;;   anchor can't be used — it's a transient, internal buffer — so dictation
;;   runs without one and the sentinel inserts the result at point.

;;; Code:

(require 'cl-lib)

(declare-function ghostel-send-string "ghostel")

(defgroup me/dictation nil
  "Local speech-to-text via parakeet-mlx."
  :group 'convenience)

(defcustom me/dictation-dir
  (expand-file-name "~/code/example/apps/cli/mac_dictate")
  "Path to the mac_dictate project directory.
The pipeline lives in mac_dictate (the canonical, locked-deps build); this
module reuses it instead of a separate copy.  `uv run' is invoked from this
directory so pyproject.toml + uv.lock are honoured — crucially the numpy<2.5
pin that keeps sounddevice's audio buffers non-silent."
  :type 'directory
  :group 'me/dictation)

(defcustom me/dictation-script
  "transcribe.py"
  "Name of the transcribe helper, relative to `me/dictation-dir'.
mac_dictate's transcribe.py is run in editor mode (--out/--flag)."
  :type 'string
  :group 'me/dictation)

(defcustom me/dictation-uv nil
  "Path to the `uv' executable used to run the helper.
nil means auto-detect (`executable-find' then known absolute locations)."
  :type '(choice (file :tag "Path") (const :tag "Auto-detect" nil))
  :group 'me/dictation)

(defcustom me/dictation-cache-dir
  (expand-file-name "emacs/parakeet-dictate"
                    (or (getenv "XDG_CACHE_HOME") "~/.cache"))
  "Directory for this module's scratch files (stop flags)."
  :type 'directory
  :group 'me/dictation)

;; Anchor token: [✎:N] where N is the job's concurrent-slot number.  Numbers
;; only grow while dictations overlap; when the active set drains the counter
;; resets to 1, so a standalone dictation is always [✎:1].  Plain buffer text
;; on purpose — the ✎: prefix makes a literal collision with prose/code
;; effectively impossible.
(defconst me/dictation--token-format "[✎:%d]")

;; --- state -----------------------------------------------------------------

(defvar me/dictation--jobs nil
  "Alist of active dictation jobs.
Each element is (ID . PLIST) where PLIST keys are:
  :process  — the Emacs process object
  :out      — output file path (final transcribed text)
  :flag     — stop-flag file path
  :token    — the anchor token inserted at record-start
  :buffer   — buffer where the anchor was inserted
During recording, `me/dictation--recording' holds that job's ID; any
number of jobs may be transcribing concurrently.")

(defvar me/dictation--recording nil
  "ID of the job currently recording, or nil.")

(defvar me/dictation--seq 1
  "Monotonic slot counter for job IDs.  Resets to 1 when all jobs drain.")

(defvar me/dictation--status nil
  "Current dictation status string shown in the mode line, or nil.")

;; Mode-line icons are Nerd Font PUA glyphs from GeistMono Nerd Font (the
;; frame font).  Unicode emoji (🎙 U+1F399, ✨ U+2728) are *not* in that
;; font, and emacs-app's NS port on the laptop has no Apple Color Emoji
;; fallback — missing glyphs render as a hex tofu box ("01F399").
(defconst me/dictation--status-recording "\uf130")    ; nf-fa-microphone
(defconst me/dictation--status-transcribing "\U000f1545") ; nf-md-shimmer

;; Show the status in the global mode line.  Guard against duplicates so the
;; config can be reloaded without piling up entries.
(unless (memq 'me/dictation--status global-mode-string)
  (add-to-list 'global-mode-string 'me/dictation--status t))

;; --- helpers --------------------------------------------------------------

(defun me/dictation--find-uv ()
  "Return the path to `uv', or nil if not found."
  (or me/dictation-uv
      (executable-find "uv")
      (cl-find-if #'file-executable-p
                  (list "~/.nix-profile/bin/uv"
                        "/opt/homebrew/bin/uv"
                        "/usr/local/bin/uv"))))

(defun me/dictation--model-cached ()
  "Non-nil if the parakeet-mlx model snapshot is cached locally.
`from_pretrained' loads it each dictation; if it's missing, HuggingFace
tries to download it and its hf_xet backend deadlocks (semaphore hang) on
this repo — hanging the editor mid-dictation.  This guard surfaces a missing
model as a clear error instead."
  (let* ((cache (or (getenv "HUGGINGFACE_HUB_CACHE")
                    (expand-file-name "hub"
                                      (or (getenv "HF_HOME")
                                          "~/.cache/huggingface"))))
         (model (expand-file-name "models--mlx-community--parakeet-tdt-0.6b-v3" cache))
         (snapshots (expand-file-name "snapshots" model)))
    (and (file-directory-p snapshots)
         (catch 'found
           (dolist (snap (directory-files snapshots t "\\`[^.]"))
             (when (directory-files snap t "\\.safetensors\\'")
               (throw 'found t)))
           nil))))

(defun me/dictation--set-status (str)
  "Set the mode-line status to STR (nil to clear) and refresh."
  (setq me/dictation--status str)
  (force-mode-line-update t))

;; A buffer that can hold an anchor: writable, not internal, not the minibuffer.
(defun me/dictation--anchorable-buffer-p (buf)
  "Return non-nil if BUF can hold a dictation anchor."
  (and (buffer-live-p buf)
       (buffer-name buf)
       (not (string-prefix-p " " (buffer-name buf)))
       (not (minibufferp buf))
       (not (buffer-local-value 'buffer-read-only buf))))

;; A ghostel terminal buffer can't hold an anchor — its text is owned by the
;; PTY process — so dictation works there *without* an anchor: the sentinel
;; types the result into the terminal via `ghostel-send-string'.  Using
;; `derived-mode-p' (not `eq') so derived terminal modes work too.
(defun me/dictation--ghostel-buffer-p (buf)
  "Return non-nil if BUF is a ghostel terminal buffer."
  (and (buffer-live-p buf)
       (with-current-buffer buf
         (derived-mode-p 'ghostel-mode))))

;; A minibuffer can't hold an anchor either — it's a transient, internal
;; buffer (its name starts with a space) that may be gone before
;; transcription finishes — so dictation works there *without* an anchor,
;; mirroring ghostel terminals: the sentinel inserts the result at point
;; when transcription completes.
(defun me/dictation--minibufferp (buf)
  "Return non-nil if BUF is a live minibuffer."
  (and (buffer-live-p buf)
       (minibufferp buf)))

(defun me/dictation--insert-placeholder (token)
  "Insert TOKEN at point in the current buffer; return non-nil on success."
  (when (me/dictation--anchorable-buffer-p (current-buffer))
    (let ((inhibit-read-only t))
      (insert token)
      t)))

(defun me/dictation--writable-buffer-p (buf)
  "Return non-nil if BUF is live, non-internal, and not read-only."
  (and (buffer-live-p buf)
       (buffer-name buf)
       (not (string-prefix-p " " (buffer-name buf)))
       (not (buffer-local-value 'buffer-read-only buf))))

(defun me/dictation--replace-placeholder (token text)
  "Replace the first occurrence of TOKEN with TEXT across writable buffers.
Returns non-nil if the token was found and replaced.

Point placement, in the buffer where the token is found:
  * If point sits on the token or at its right edge — the common
    didn't-move-the-cursor case — point moves to the END of the
    inserted text so keyboard typing continues after the dictation.
  * Otherwise point is left where it is: a cursor moved to the
    anchor's left stays before the new text, and a cursor moved away
    to edit elsewhere stays put (not yanked back)."
  (let ((inhibit-read-only t)
        found-buf token-start token-end insert-end)
    (catch 'done
      (dolist (buf (buffer-list))
        (when (me/dictation--writable-buffer-p buf)
          (with-current-buffer buf
            (save-excursion
              (save-restriction
                (widen)
                (goto-char (point-min))
                (when (search-forward token nil t)
                  (setq token-start (match-beginning 0)
                        token-end   (point)
                        found-buf    buf)
                  (throw 'done t))))))))
    (when found-buf
      (with-current-buffer found-buf
        ;; Snapshot point with a tracking marker before mutating the
        ;; buffer.  insertion-type t is essential: when point sits exactly
        ;; at the token's right edge (the record-start position, unchanged
        ;; by the user), a default (nil) marker would survive the
        ;; delete+insert stuck at the START of the new text — landing the
        ;; cursor before, not after, the dictation.  Branch on where point
        ;; is relative to the freshly located token:
        ;;   on/after the token  -> land at the END of the new text
        ;;   before/elsewhere    -> leave point wherever it tracks to
        (let* ((pt-mark (copy-marker (point) t))
               (pt (marker-position pt-mark))
               (on-token-p (and (> pt token-start)
                                (<= pt token-end))))
          (delete-region token-start token-end)
          (goto-char token-start)
          (insert text)
          (setq insert-end (point))
          (if on-token-p
              (progn
                (goto-char insert-end)
                (when (eolp) (insert " ")))
            (goto-char (marker-position pt-mark)))
          (set-marker pt-mark nil))))
    found-buf))

(defun me/dictation--remove-placeholder (token)
  "Delete TOKEN from the first writable buffer that contains it."
  (let ((inhibit-read-only t))
    (catch 'done
      (dolist (buf (buffer-list))
        (when (me/dictation--writable-buffer-p buf)
          (with-current-buffer buf
            (save-excursion
              (save-restriction
                (widen)
                (goto-char (point-min))
                (when (search-forward token nil t)
                  (delete-region (match-beginning 0) (point))
                  (throw 'done t))))))))))

(defun me/dictation--last-rms ()
  "Return the most recent `captured audio rms' from the log as a float, or nil.
mac_dictate logs to /tmp/mac_dictate.log."
  (let ((logf "/tmp/mac_dictate.log"))
    (when (file-exists-p logf)
      (with-temp-buffer
        (insert-file-contents logf)
        (goto-char (point-max))
        (when (re-search-backward "captured audio rms=\\([0-9.]+\\)" nil t)
          (string-to-number (match-string 1)))))))

(defun me/dictation--insert-at-cursor (text)
  "Insert TEXT at the cursor of the current writable buffer, else warn."
  (if (me/dictation--writable-buffer-p (current-buffer))
      (let ((inhibit-read-only t))
        (insert text))
    (message "dictation: no writable buffer to insert into; text: %s" text)))

;; --- start / stop ----------------------------------------------------------

(defun me/dictation--start ()
  "Begin a dictation recording."
  (let ((uv (me/dictation--find-uv))
        (script (expand-file-name me/dictation-script me/dictation-dir)))
    (unless uv
      (user-error "dictation: `uv' not found on PATH"))
    (unless (file-exists-p script)
      (user-error "dictation: transcribe.py not found at %s" script))
    ;; Never overlap jobs: a still-running previous process holds the mic
    ;; (new captures come back near-silent) and two processes sharing the
    ;; input device can deadlock PortAudio teardown.  A job's process lives
    ;; until transcription finishes and the sentinel removes it, so this
    ;; bites exactly while a previous dictation is still in flight.
    (dolist (job me/dictation--jobs)
      (when (process-live-p (plist-get (cdr job) :process))
        (user-error "dictation: previous dictation still finishing — \
wait for it to insert, then press %s again"
                    (key-description
                     (car (where-is-internal #'me/dictation-toggle))))))
    (unless (me/dictation--model-cached)
      (user-error "dictation: parakeet model not cached (~3.7GB). \
Run `rebuild' on the laptop to fetch it, then retry"))
    (let* ((buf (current-buffer))
           (id me/dictation--seq)
           (anchorless (or (me/dictation--ghostel-buffer-p buf)
                           (me/dictation--minibufferp buf)))
           (token (and (not anchorless)
                       (format me/dictation--token-format id))))
      (unless (or anchorless (me/dictation--insert-placeholder token))
        (user-error "dictation: can't insert an anchor in this buffer"))
      (let* ((out (make-temp-file "dictation-"))
             (flag (expand-file-name (format "stop_%d" id) me/dictation-cache-dir))
             ;; Editor mode: mac_dictate writes the transcribed text to OUT and
             ;; stops recording when FLAG is created.  Run from me/dictation-dir
             ;; so `uv run' uses pyproject.toml + uv.lock (locked deps, incl. the
             ;; numpy<2.5 pin).  Device toggling + word replacements are owned by
             ;; mac_dictate's config, not passed here.
             (args (list uv "run" "python" script
                         "--out" out "--flag" flag))
             ;; `make-process' inherits `default-directory', so bind it to the
             ;; project dir for the duration of the launch.
             (default-directory me/dictation-dir))
        (make-directory me/dictation-cache-dir t)
        (when (file-exists-p flag) (delete-file flag))
        (let ((proc (make-process
                     :name (format "parakeet-dictation-%d" id)
                     :command args
                     :noquery t
                     :sentinel (lambda (p _e) (me/dictation--sentinel p id)))))
          (set-process-query-on-exit-flag proc nil)
          (setq me/dictation--jobs
                (cons (list id :process proc :out out :flag flag
                            :token token :buffer buf)
                      me/dictation--jobs)
                me/dictation--seq (1+ me/dictation--seq)
                me/dictation--recording id)
          (me/dictation--set-status me/dictation--status-recording)
          (message "dictation: recording… press %s to stop"
                   (key-description
                    (car (where-is-internal #'me/dictation-toggle)))))))))

(defun me/dictation--stop ()
  "Stop the active recording; python transcribes and the sentinel inserts."
  (let ((job (assq me/dictation--recording me/dictation--jobs)))
    (setq me/dictation--recording nil)
    (when job
      (make-directory me/dictation-cache-dir t)
      ;; Creating the flag file ends python's recording loop; the process then
      ;; transcribes and exits, firing `me/dictation--sentinel'.
      (with-temp-file (plist-get (cdr job) :flag))
      (me/dictation--set-status me/dictation--status-transcribing)
      (message "dictation: transcribing…"))))

(defun me/dictation--sentinel (process id)
  "Process sentinel for dictation job ID.
Reads the transcribed text from the output file, replaces the job's
anchor token with it, and cleans up scratch files."
  (let* ((job (assq id me/dictation--jobs))
         (plist (cdr job))
         (token (plist-get plist :token))
         (buf (plist-get plist :buffer))
         (out (plist-get plist :out))
         (flag (plist-get plist :flag))
         (code (process-exit-status process))
         (text (and (file-exists-p out)
                    (with-temp-buffer
                      (insert-file-contents out)
                      (buffer-string)))))
    ;; Best-effort cleanup of this job's scratch files.
    (ignore-errors (delete-file out))
    (ignore-errors (delete-file (concat out ".wav")))
    (ignore-errors (delete-file flag))
    (when (buffer-live-p (process-buffer process))
      (kill-buffer (process-buffer process)))
    (setq me/dictation--jobs (assq-delete-all id me/dictation--jobs))
    (unless me/dictation--jobs
      (setq me/dictation--seq 1)
      (me/dictation--set-status nil))
    (cond
     ;; Exit code 3 (reserved by transcribe.py): the captured audio was
     ;; below the speech threshold.  Distinguish by the actual RMS:
     ;;   * exactly 0.0  -> the device produced no audio at all (dead device /
     ;;     ABI break).  With mac_dictate's locked deps this is rare.
     ;;   * small > 0    -> quiet room / didn't speak loudly enough / mic muted.
     ;;     This is the normal "nothing to transcribe" case, not a failure.
     ((= code 3)
      (when token (me/dictation--remove-placeholder token))
      (let ((rms (me/dictation--last-rms)))
        (if (and rms (< rms 1e-6))
            (message "dictation: mic captured NO audio (rms=0.0) — the input \
device produced nothing. Check the mic / input device is connected.")
          (message "dictation: audio was too quiet to transcribe (rms=%S) — \
speak louder or move closer to the mic, then try again." rms))))
     ((or (/= code 0) (null text))
      (when token (me/dictation--remove-placeholder token))
      (message "dictation: transcription failed (code %d)" code))
     ((string-empty-p text)
      (when token (me/dictation--remove-placeholder token))
      (message "dictation: no transcription returned"))
     ;; Replace the anchor token with the text.  If the token was deleted /
     ;; moved somewhere unsearchable, fall back to the live cursor so the text
     ;; isn't lost.
      ((me/dictation--ghostel-buffer-p buf)
       ;; No anchor in a terminal buffer: type the text straight into the PTY.
       (if (not (buffer-live-p buf))
           (message "dictation: terminal buffer gone; text: %s" text)
         (with-current-buffer buf (ghostel-send-string text))
         (message "dictation: sent to terminal")))
      ((me/dictation--minibufferp buf)
       ;; No anchor in the minibuffer either: insert the result at point if
       ;; it's still alive (the user may have submitted/aborted it while
       ;; transcription was running).
       (if (not (buffer-live-p buf))
           (message "dictation: minibuffer gone; text: %s" text)
         (with-current-buffer buf
           (let ((inhibit-read-only t))
             (insert text)))
         (message "dictation: inserted")))
       ((and token (me/dictation--replace-placeholder token text))
      (message "dictation: inserted"))
     (t
      (me/dictation--insert-at-cursor text)
      (message "dictation: anchor not found, inserted at cursor")))))

;;;###autoload
(defun me/dictation-toggle ()
  "Toggle parakeet dictation.
If idle, insert a `[✎:N]' anchor at the cursor and start recording.
If recording, stop and transcribe (the result replaces the anchor when
ready)."
  (interactive)
  (if me/dictation--recording
      (me/dictation--stop)
    (me/dictation--start)))

;; --- key binding -----------------------------------------------------------
;; `s-d' (Cmd-D for Dictate).  Works in any meow state: meow's state keymaps
;; only shadow keys they define explicitly, and `s-d' isn't among them, so it
;; falls through to this global binding.  (emacs reserves `s-o' for
;; `next-buffer', so dictation binds `s-d'.)
(global-set-key (kbd "s-d") #'me/dictation-toggle)

(provide 'dictation)
;;; dictation.el ends here
