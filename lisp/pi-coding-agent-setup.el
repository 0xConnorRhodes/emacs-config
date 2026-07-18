;;; pi-coding-agent-setup.el --- load the vendored fork + devsession attach -*- lexical-binding: t; -*-
;;;
;;; pi-coding-agent is vendored at lisp/pi-coding-agent/ (forked from
;;; dnouri/pi-coding-agent upstream @ v2.6.0, commit 2b6a27f).  This private
;;; fork carries a narrow "external transport" extension (see
;;; pi-coding-agent-core.el): instead of spawning `pi --mode rpc' itself,
;;; the session can run an arbitrary argv as the JSON-RPC pipe.  We use that
;;; to point each session at a *persistent, server-side* Pi via
;;; `ssh HOST cloud-devsession raw-attach <id>' — Emacs becomes a
;;; reconnectable client, and closing the laptop leaves the agent running
;;; under its mainframe systemd supervisor (cloud-devsession R20/R21).
;;;
;;; The chat buffer's `default-directory' is the job worktree's TRAMP path,
;;; so `RET' on a file in tool output opens the right remote file on demand
;;; (nothing auto-opens; primary review stays the cloud-devsession
;;; approve -> local `git pull' loop).
;;;
;;; P2 (this file) ships the transport + a low-level open primitive plus a
;;; minimal interactive attach (prompts for a session id).  P3 will add the
;;; Emacs-native roster (consult over `cloud-devsession list') that calls
;;; `me/pi-coding-agent-open-job' for the selected job, replacing the `dvs'
;;; TUI entirely.

(require 'subr-x)                       ; string-trim
(require 'json)
(require 'package)                     ; package-installed-p / package-install / package-alist (always loaded; package-setup runs first)
(require 'cl-lib)                      ; cl-remove-if-not (roster filtering)

(declare-function pi-coding-agent--setup-session        "pi-coding-agent")
(declare-function pi-coding-agent--show-session-buffers "pi-coding-agent")
(declare-function pi-coding-agent-quit                  "pi-coding-agent-input")
(declare-function pi-coding-agent--get-chat-buffer      "pi-coding-agent-ui")
(defvar pi-coding-agent-transport)
(defvar pi-coding-agent-external-command)
(defvar pi-coding-agent-chat-mode-map)
(defvar pi-coding-agent-input-mode-map)
(defvar pi-coding-agent-quit-without-confirmation)

;;; --- in-session devsession job identity --------------------------------
;; Stamped buffer-locally on BOTH the chat and input buffers when a job is
;; opened, so in-session commands (retire via `C-c r') work from either pane
;; without re-selecting the job in the minibuffer.
(defvar-local me/pi-coding-agent--job-host nil
  "SSH host of the cloud-devsession job this buffer's session is attached to.")
(defvar-local me/pi-coding-agent--job-session-id nil
  "cloud-devsession session-id this buffer's session is attached to.")
(defvar-local me/pi-coding-agent--job-label nil
  "Label of the cloud-devsession job this buffer's session is attached to.")

;;; --- declarative dependency ensure --------------------------------------
;; pi-coding-agent (vendored) requires transient >= 0.9.0, but Emacs bundles an
;; older copy.  `use-package' :ensure cannot self-heal this: a built-in always
;; reads as "installed", so we check the version and install/upgrade from the
;; archive explicitly, binding `package-install-upgrade-built-in' so the
;; built-in may be replaced.  This file is required from init.el, so the check
;; runs at every startup with zero imperative steps; the upgrade is active
;; after the next restart, like any package install.  (The binding is scoped,
;; not global, so only this install may replace a built-in.)
(defconst me/pi-coding-agent--min-transient '(0 9 0)
  "Minimum transient version (as a version list) required by the vendored
pi-coding-agent.  Compared with `version-list-<'.")

(defvar package-install-upgrade-built-in)   ; declared special so `let' binds it dynamically; defined in package.el

;; Skip entirely under `noninteractive' (batch, incl. byte-compilation) so the
;; require from init.el never performs package I/O at compile time.
(unless noninteractive
  ;; Install/upgrade transient from the archive when the *installed* (elpa)
  ;; copy is absent or older than required.  We deliberately do NOT use
  ;; `package-installed-p': it counts the older BUILT-IN transient as
  ;; satisfying any version, so it would skip the upgrade and leave
  ;; pi-coding-agent loading the built-in (0.7.x).  `package-alist' lists only
  ;; actually-installed packages, so it reflects the real elpa copy.  Idempotent
  ;; once a sufficient version is installed.  `package-install-upgrade-built-in'
  ;; is bound so the built-in may be replaced; the upgrade is active after the
  ;; next restart.
  (let ((installed (when-let* ((cell (assq 'transient package-alist)))
                     (package-desc-version (cadr cell)))))
    (when (or (not installed)
              (version-list-< installed me/pi-coding-agent--min-transient))
      (condition-case err
          (let ((package-install-upgrade-built-in t))
            (package-install 'transient)
            (message "pi-coding-agent: upgraded transient to >= 0.9.0; restart Emacs to activate"))
        (error
         ;; Never let a package-archive hiccup block startup: warn with a
         ;; fallback recipe instead.  The declarative path is what runs normally.
         (display-warning
          'pi-coding-agent
          (format "Could not auto-upgrade transient to >= 0.9.0 (required by the\nvendored pi-coding-agent): %s\nSet `package-install-upgrade-built-in' to t, then M-x package-install RET transient RET."
                  (error-message-string err))
          :warning))))))

;;; --- config --------------------------------------------------------------

(defgroup me-pi-coding-agent nil
  "pi-coding-agent vendored fork + cloud-devsession attach integration."
  :group 'tools)

(defcustom me-pi-coding-agent-host "m"
  "SSH host running `cloud-devsession' (the server-side Pi supervisor).
Empty string means run locally."
  :type 'string
  :group 'me-pi-coding-agent)

(defcustom me-pi-coding-agent-remote-bin "cloud-devsession"
  "Name/path of the cloud-devsession binary on the remote host."
  :type 'string
  :group 'me-pi-coding-agent)

;;; --- package load --------------------------------------------------------

(use-package transient          )   ; dep of pi-coding-agent (built into Emacs 29+)
(use-package md-ts-mode           )   ; markdown tree-sitter (chat/input buffers)
(use-package markdown-table-wrap  )   ; pretty pipe tables

;; Vendored in lisp/pi-coding-agent/ (on `load-path' via init.el); `:ensure nil'
;; because it isn't on an archive.  NOT demanded: the package pulls in
;; tree-sitter grammars and a transient>=0.9.0 check, so we load it lazily on
;; first attach (`require' inside `me/pi-coding-agent-open-job') rather than at
;; startup.  The three deps above are ensured-installed at startup (global
;; `use-package-always-ensure') but likewise not loaded until then.
;;
;; Prereq on the laptop Emacs: transient >= 0.9.0.  Emacs bundles an older
;; copy; set `package-install-upgrade-built-in' to t and install/upgrade
;; `transient' from MELPA once, then restart.  (See the vendored README.org.)
(use-package pi-coding-agent :ensure nil)

;;; --- cloud-devsession job lookup ----------------------------------------

(defun me/pi-coding-agent--list-jobs ()
  "Return the `cloud-devsession list' job list (plists), or nil.
Runs `cloud-devsession list' over SSH (or locally) and JSON-decodes it.
Returns nil on any failure (ssh down, parse error)."
  (let* ((default-directory (expand-file-name "~/"))
         (cmd (concat me-pi-coding-agent-remote-bin " list"))
         (argv (if (string-empty-p me-pi-coding-agent-host)
                   (list "sh" "-c" cmd)
                 (list "ssh" me-pi-coding-agent-host cmd)))
         (raw (condition-case nil
                 (string-trim
                  (shell-command-to-string
                   (mapconcat #'shell-quote-argument argv " ")))
               (error nil))))
    (and raw
         (not (string-empty-p raw))
         (condition-case nil
             (let ((json-object-type 'plist)
                   (json-array-type 'list))
               (json-read-from-string raw))
           (error nil)))))

(defun me/pi-coding-agent--find-job (session-id)
  "Return the job plist for SESSION-ID from `cloud-devsession list', or nil."
  (seq-find (lambda (j)
              (equal session-id (plist-get j :session_id)))
            (me/pi-coding-agent--list-jobs)))

;;; --- open a server-side Pi session in Emacs -----------------------------

(defun me/pi-coding-agent-open-job (host session-id &optional worktree-path label)
  "Open a native pi-coding-agent session for cloud-devsession job SESSION-ID.

HOST is the SSH host running cloud-devsession; the JSON-RPC pipe is
`ssh HOST cloud-devsession raw-attach SESSION-ID' (external transport).
WORKTREE-PATH is the job's worktree on HOST (absolute); the chat buffer's
`default-directory' is set to its TRAMP path so file navigation from tool
output opens the right remote file.  When WORKTREE-PATH is nil it is
looked up via `cloud-devsession list'.

The server-side Pi keeps running after Emacs disconnects (it is supervised
by a cloud-devsession systemd unit); re-calling this for the same job
reattaches to the live session, replaying recent buffered events."
  (interactive
   (list me-pi-coding-agent-host
         (read-string "cloud-devsession session id: ")))
  ;; Load the vendored package lazily (see the use-package form above): pulls
  ;; md-ts-mode + grammars and runs the transient>=0.9.0 check now, not at
  ;; startup.  Idempotent once loaded.
  (require 'pi-coding-agent)
  (unless (and host (not (string-empty-p host)))
    (user-error "Set `me-pi-coding-agent-host' (the cloud-devsession SSH host)"))
  (unless worktree-path
    (let ((job (me/pi-coding-agent--find-job session-id)))
      (unless job
        (user-error "no cloud-devsession job found for session id %S" session-id))
      (setq worktree-path (plist-get job :worktree_path))
      (unless worktree-path
        (user-error "job %S has no worktree_path on the server" session-id))))
  ;; `pi-coding-agent-transport'/`-external-command' are `defvar-local', so
  ;; a plain `setq' would bind them in THIS (calling) buffer only; the
  ;; freshly-created chat buffer would still read the global default
  ;; ('subprocess), skip external mode, and run the remote `pi' lookup that
  ;; has no pi on the laptop.  Use `setq-default' so the new chat buffer
  ;; inherits 'external + this job's pipe command during setup, then restore
  ;; the default afterwards so a later upstream `M-x pi-coding-agent' (local
  ;; subprocess) is unaffected.
  (setq-default pi-coding-agent-transport 'external)
  (setq-default pi-coding-agent-external-command
                (list "ssh" host me-pi-coding-agent-remote-bin "raw-attach" session-id))
  (let* ((tramp-dir (format "/ssh:%s:%s" host worktree-path))
         (default-directory tramp-dir)
         (chat-buf (condition-case err
                       (pi-coding-agent--setup-session tramp-dir)
                     (error
                      (setq-default pi-coding-agent-transport 'subprocess)
                      (setq-default pi-coding-agent-external-command nil)
                      (signal (car err) (cdr err))))))
    ;; Freeze transport per-buffer so a later attach to a different job (which
    ;; setq-defaults again) never disturbs this chat buffer's transport.
    (with-current-buffer chat-buf
      (setq-local pi-coding-agent-transport 'external)
      (setq-local pi-coding-agent-external-command
                  (list "ssh" host me-pi-coding-agent-remote-bin
                        "raw-attach" session-id)))
    ;; Stamp the job identity on BOTH panes so in-session commands (retire via
    ;; `C-c r') work whether you're reading the chat or composing in the input.
    (let ((input-buf (buffer-local-value 'pi-coding-agent--input-buffer chat-buf)))
      (dolist (b (list chat-buf input-buf))
        (when (buffer-live-p b)
          (with-current-buffer b
            (setq-local me/pi-coding-agent--job-host host)
            (setq-local me/pi-coding-agent--job-session-id session-id)
            (setq-local me/pi-coding-agent--job-label label)))))
    ;; External mode was only needed for this setup; restore the default.
    (setq-default pi-coding-agent-transport 'subprocess)
    (setq-default pi-coding-agent-external-command nil)
    (pi-coding-agent--show-session-buffers
     chat-buf (buffer-local-value 'pi-coding-agent--input-buffer chat-buf))
    chat-buf))

;;;###autoload
(defalias 'me/pi-coding-agent-attach #'me/pi-coding-agent-open-job)

;;; --- roster: pick a job from a completion buffer -----------------------

(defun me/pi-coding-agent--job-display (job)
  "Completion-candidate string for a JOB plist (from `cloud-devsession list')."
  (let* ((status  (or (plist-get job :status) "?"))
         (label   (or (plist-get job :label) "?"))
         (sid     (or (plist-get job :session_id) "?"))
         (harness (or (plist-get job :harness) "?"))
         (prompt  (string-trim (or (plist-get job :initial_prompt) "")))
         (mark    (pcase status ("running" "●") ("queued" "○") (_ "·")))
         (prompt1 (truncate-string-to-width
                   (replace-regexp-in-string "[\n\r]+" " " prompt) 56 0 nil t)))
    (format "%s %-16s %-10s %-42s %s" mark label harness sid prompt1)))

;;;###autoload
(defun me/pi-coding-agent-attach-job ()
  "Pick a running cloud-devsession job from a completion buffer and attach.
Lists running (and queued) `pi'-harness jobs from `cloud-devsession list'
over SSH; selecting a running job opens it in the native pi-coding-agent
UI via `me/pi-coding-agent-open-job'.  Queued jobs are shown with a hollow
marker but cannot be attached until promoted to a run slot.  Non-pi and
gone jobs are hidden (raw-attach only speaks the pi harness's bridge)."
  (interactive)
  (let ((host me-pi-coding-agent-host))
    (unless (and host (not (string-empty-p host)))
      (user-error "Set `me-pi-coding-agent-host' to the cloud-devsession SSH host"))
    (let* ((all (or (me/pi-coding-agent--list-jobs)
                    (user-error "`cloud-devsession list' failed (ssh down?)")))
           (show (cl-remove-if-not
                  (lambda (j)
                    (and (equal (plist-get j :harness) "pi")
                         (member (plist-get j :status) '("running" "queued"))))
                  all)))
      (if (null show)
          (message "no running/queued pi jobs")
        (let* ((cands (mapcar (lambda (j) (cons (me/pi-coding-agent--job-display j) j)) show))
               (choice (completing-read "Attach to devsession job: " (mapcar #'car cands) nil t))
               (job (cdr (assoc choice cands))))
          (when job
            (if (equal (plist-get job :status) "queued")
                (user-error "Job is queued -- it starts when a run slot opens")
              (me/pi-coding-agent-open-job host
                                           (plist-get job :session_id)
                                           (plist-get job :worktree_path)
                                           (plist-get job :label)))))))))

;;; --- in-session retire (C-c r) ------------------------------------------

(defun me/pi-coding-agent-retire-job ()
  "Retire the devsession job attached to this pi-coding-agent session, then quit.
Runs `cloud-devsession rm <id>' on the job's host: stops the agent (the
systemd unit is SIGTERM'd, pi exits, the bridge tears down), marks the job
gone, and KEEPS the worktree so `cloud-devsession approve' still works.
Reads the job's host + session-id from this buffer's buffer-locals (set
when the session was opened); asks for confirmation; runs asynchronously
so Emacs never blocks.  On a successful rm the chat/input windows are
closed automatically (pi-coding-agent-quit, without its running-process
prompt -- we just stopped the agent deliberately)."
  (interactive)
  (let* ((chat-buf (pi-coding-agent--get-chat-buffer))
         (host me/pi-coding-agent--job-host)
        (sid me/pi-coding-agent--job-session-id)
        (label me/pi-coding-agent--job-label))
    (unless (and host sid)
      (user-error "This buffer isn't attached to a cloud-devsession job"))
    (unless (y-or-n-p
             (format "Retire job %s/%s? Stops the agent on %s, then closes this session; the worktree is kept (approve still works). "
                     (or label "?") sid host))
      (user-error "Retire cancelled"))
    (let* ((default-directory (expand-file-name "~/"))
           (buf (generate-new-buffer (format " *devsession rm %s*" sid))))
      (message "retiring %s/%s…" (or label "?") sid)
      (make-process
       :name (format "devsession-rm-%s" sid)
       :buffer buf
       :connection-type 'pipe
       :command (list "ssh" host me-pi-coding-agent-remote-bin "rm" sid)
       :sentinel
       (lambda (proc _event)
         (when (memq (process-status proc) '(exit signal))
           (let ((code (process-exit-status proc))
                 (out (with-current-buffer (process-buffer proc)
                        (string-trim (buffer-string)))))
             (when (buffer-live-p (process-buffer proc))
               (kill-buffer (process-buffer proc)))
             (if (eq code 0)
                 (progn
                   (message "retired %s/%s" (or label "?") sid)
                   (when (buffer-live-p chat-buf)
                     (with-current-buffer chat-buf
                       (let ((pi-coding-agent-quit-without-confirmation t))
                         (pi-coding-agent-quit)))))
               (message "retire %s/%s failed (exit %d): %s"
                        (or label "?") sid code out)))))))))

;;; --- in-session approve (C-c C-a) ---------------------------------------

(defun me/pi-coding-agent-approve-job ()
  "Approve (ship) the devsession job attached to this pi-coding-agent session.
Runs `cloud-devsession approve <id>' on the job's host: the agent is asked
for a conventional-commit message, the session's work is squashed into one
commit with that message, rebased onto the base branch, and pushed.  On
success the work is on the base branch of the remote -- pull your local
clone to land it (the agent itself is left running; use `C-c C-r' to retire
it once you've confirmed the push).  Reads the job's host + session-id from
this buffer's buffer-locals; asks for confirmation; runs asynchronously so
Emacs never blocks during the agent's commit-message turn."
  (interactive)
  (let ((host me/pi-coding-agent--job-host)
        (sid me/pi-coding-agent--job-session-id)
        (label me/pi-coding-agent--job-label))
    (unless (and host sid)
      (user-error "This buffer isn't attached to a cloud-devsession job"))
    (unless (y-or-n-p
             (format "Approve job %s/%s? Asks the agent for a commit message, squashes the work onto %s's base, and pushes. "
                     (or label "?") sid host))
      (user-error "Approve cancelled"))
    (let* ((default-directory (expand-file-name "~/"))
           (buf (generate-new-buffer (format " *devsession approve %s*" sid))))
      (message "approving %s/%s (asking the agent for a commit message)…" (or label "?") sid)
      (make-process
       :name (format "devsession-approve-%s" sid)
       :buffer buf
       :connection-type 'pipe
       :command (list "ssh" host me-pi-coding-agent-remote-bin "approve" sid)
       :sentinel
       (lambda (proc _event)
         (when (memq (process-status proc) '(exit signal))
           (let* ((code (process-exit-status proc))
                  (out (with-current-buffer (process-buffer proc)
                         (string-trim (buffer-string)))))
             (when (buffer-live-p (process-buffer proc))
               (kill-buffer (process-buffer proc)))
             (if (eq code 0)
                 (let ((last (car (last (split-string out "\n" t)))))
                   (message "approved %s/%s: %s; pull your local %s repo"
                            (or label "?") sid (or last out) (or label "?")))
               (message "approve %s/%s failed (exit %d): %s"
                        (or label "?") sid code out)))))))))

;; In-session devsession keybindings, in BOTH the chat and input mode maps so
;; they work whether you're reading the conversation or composing.  Applied
;; after pi-coding-agent loads (it is lazy).  `C-c <letter>' is the
;; user-reserved keyspace (Emacs convention); fine for a personal config.
(with-eval-after-load 'pi-coding-agent
  (dolist (map (list pi-coding-agent-chat-mode-map
                     pi-coding-agent-input-mode-map))
    (define-key map (kbd "C-c C-r") #'me/pi-coding-agent-retire-job)
    (define-key map (kbd "C-c C-a") #'me/pi-coding-agent-approve-job)
    (define-key map (kbd "C-c C-q") #'pi-coding-agent-quit))
  ;; `C-c C-r' shadows pi-coding-agent's built-in "resume session" (still
  ;; reachable via the C-c C-p menu).  Quit moves off the bare `q' (easy to
  ;; brush while browsing) to `C-c C-q'.
  (define-key pi-coding-agent-chat-mode-map (kbd "q") nil))

(provide 'pi-coding-agent-setup)
;;; pi-coding-agent-setup.el ends here
