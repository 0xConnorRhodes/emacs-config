;;; eshell-conf.el --- Eshell configuration -*- lexical-binding: t; -*-
;;;
;;; Centralizes eshell customization. More will be added here over time
;;; (prompt, plan-files, etc.).
;;;
;;; Eshell is the primary shell (opened via `SPC d d').  Full-screen TUI
;;; apps don't run well inside it, so `ghostel-eshell-visual-command-mode'
;;; routes any program in `eshell-visual-commands' to a fresh Ghostel
;;; buffer in the current directory.  Adding a new TUI app is a one-liner:
;;; add its name to `eshell-visual-commands' below.
;;;
;;; Shell aliases (e.g. `oc' -> `opencode') live in the tracked file
;;; eshell/alias, not here.  An alias expands before command resolution,
;;; so aliasing a TUI to a name already in `eshell-visual-commands' routes
;;; it through Ghostel automatically.

;; meow is installed by package.el at runtime; it is not on `load-path'
;; during batch compilation, so tell the byte compiler about the variable.
(defvar meow-mode-state-list)
(defvar eshell-visual-commands)
(defvar eshell-destroy-buffer-when-process-dies)
;; Defined in em-dirs.el, which loads with the first eshell buffer (later
;; than the `eshell' feature); the declaration just silences the compiler.
(defvar eshell-list-files-after-cd)
(declare-function ghostel-eshell-visual-command-mode "ghostel-eshell"
                  (&optional arg))
(declare-function eshell/cd "eshell" (&optional arg))

;; Start new eshell buffers in meow insert (keys go to the prompt).
;; meow's own buffer init (`meow--enable') calls `meow--mode-get-state',
;; which consults this alist — forcing the state in a hook instead gets
;; reset by `meow--enable'.
(with-eval-after-load 'meow
  (add-to-list 'meow-mode-state-list '(eshell-mode . insert)))

;; Route eshell "visual" (full-screen TUI) commands to Ghostel.  Deferred
;; until eshell loads so it doesn't pull Ghostel in at startup.  Any
;; program added to `eshell-visual-commands' then runs in a Ghostel
;; terminal buffer in the cwd, whether invoked directly or via an alias.
;;
;; NB: this deliberately avoids `use-package ... :after eshell :config'.
;; That form expands to `(eval-after-load 'eshell (eval-after-load
;; 'ghostel-eshell ...))' — it waits for ghostel-eshell to load but never
;; loads it (no :commands/:hook/:bind to trigger an autoload), so the
;; :config never ran and the mode stayed off.  An explicit `require'
;; inside `with-eval-after-load' actually loads the package.
(with-eval-after-load 'eshell
  (require 'ghostel-eshell)
  (ghostel-eshell-visual-command-mode 1))

;; `opencode' is a TUI, so add it to `eshell-visual-commands'.  This MUST
;; run after `em-term' loads — `eshell-visual-commands' is defined there,
;; and em-term only loads when the first eshell buffer starts (later than
;; the `eshell' feature itself).  Doing the add at top level errors on a
;; void variable; `with-eval-after-load' fires reliably once em-term has
;; defined it.
;;
;; NB: `android-release' is deliberately NOT in this list — it needs more
;; than plain visual routing (see `eshell/android-release' below).
;;
;; `eshell-destroy-buffer-when-process-dies' makes Ghostel's visual-command
;; buffer close when the app quits instead of lingering on `[Process
;; exited]'.  ghostel-eshell--exec-visual copies this value into the
;; buffer-local `ghostel-kill-buffer-on-exit', and ghostel's exit sentinel
;; then kills the buffer when it's non-nil.
(with-eval-after-load 'em-term
  (dolist (cmd '("opencode"
                 "claude"
                 "et"
                 "agy"
                 "pi"
                 "vtb"))
    (add-to-list 'eshell-visual-commands cmd))
  (setq eshell-destroy-buffer-when-process-dies t))

;;; --- android-release: visual run, summary kept in eshell ----------------
;; `android-release' (~/code/example/scripts/bin) needs a real terminal while
;; it runs — the fzf app picker and gradle's build output — so it runs as a
;; visual command via `eshell-exec-visual' (Ghostel, thanks to
;; `ghostel-eshell-visual-command-mode').  But the Ghostel buffer is killed
;; the instant the build finishes (`eshell-destroy-buffer-when-process-dies'
;; above), taking every "==> notes v19 ..." summary line with it, so the new
;; APK version was unreadable once the buffer closed.
;;
;; Fix: keep the visual routing but hand the summary over a second channel.
;; The script tees its own progress lines to `my/android-release-log'
;; (gradle output is not teed); an exit hook registered on the Ghostel
;; buffer re-inserts that tail into the originating eshell buffer, above the
;; prompt, so it lingers in the eshell like normal command output.  On a
;; failed build the Ghostel buffer is kept instead (`q' dismisses) so the
;; full gradle error stays readable.
(defvar my/android-release-log
  (expand-file-name "~/.cache/android-release/last.log")
  "Where scripts/bin/android-release tees its own progress lines.
Truncated at the start of every run; subprocess (gradle/rsync) output
is not captured — on failure the Ghostel buffer is kept for that.")

(defvar my/android-release-tail-lines 60
  "Maximum number of log lines `eshell/android-release' re-inserts into
the eshell buffer when a build finishes.  The log holds only the
script's own ==> progress/summary lines, so this is normally the whole
run; the cap just bounds a long multi-app series.")

(defvar ghostel-exit-functions)
(defvar ghostel-kill-buffer-on-exit)
(defvar eshell-last-output-start)
(declare-function eshell-exec-visual "em-term" (&rest args))
(declare-function eshell-external-command "esh-ext" (command args))
(declare-function eshell-interactive-output-p "esh-io" (&optional index))

(defun my/android-release--log-tail ()
  "Return the tail of `my/android-release-log', or nil if empty/absent."
  (when (file-readable-p my/android-release-log)
    (with-temp-buffer
      (insert-file-contents my/android-release-log)
      (goto-char (point-max))
      (forward-line (- my/android-release-tail-lines))
      (string-trim
       (buffer-substring-no-properties (point) (point-max))))))

(defun my/android-release--report (eshell-buf event)
  "Insert the build summary into ESHELL-BUF; called from Ghostel's exit hook.
EVENT is the process exit description.  Runs buffer-locally in the exiting
Ghostel buffer — and, crucially, *before* its sentinel consults
`ghostel-kill-buffer-on-exit' — so a failed build can flip that to nil and
keep the buffer (full gradle error) around; `q' dismisses it.  Either way
the teed summary lands in the eshell buffer above the prompt."
  (unless (string-match-p "\\`finished" (or event ""))
    (setq-local ghostel-kill-buffer-on-exit nil))
  (when (buffer-live-p eshell-buf)
    (let ((tail (my/android-release--log-tail)))
      (if tail
          (with-current-buffer eshell-buf
            ;; `eshell-last-output-start' is the start of the current prompt
            ;; (the prompt itself is inserted through eshell's output filter,
            ;; which sets the marker); inserting there puts the summary above
            ;; the prompt so it reads like ordinary command output, without
            ;; disturbing anything typed at the prompt since.
            (save-excursion
              (goto-char (or eshell-last-output-start (point-max)))
              (let ((inhibit-read-only t))
                (insert tail "\n"))))
        ;; Distinguish a stale config (this builtin never ran) from a
        ;; log-handoff failure: no summary AND no message means the builtin
        ;; didn't run at all — restart Emacs; eshell-conf.el only loads at
        ;; startup, a pull alone doesn't reload a running session.
        (message "android-release: no summary inserted (log missing/empty: %s)"
                 my/android-release-log)))))

(defun eshell/android-release (&rest args)
  "Run `android-release' as a visual command, keeping its summary in eshell.
The build needs a real terminal (fzf app picker, gradle output), so it is
dispatched through `eshell-exec-visual' — a Ghostel buffer under
`ghostel-eshell-visual-command-mode'.  When the build exits, the summary
lines the script teed to `my/android-release-log' are inserted back into
this eshell buffer, so the new APK version survives the Ghostel buffer's
death.  On a failed build the Ghostel buffer is kept around instead
\(`q' dismisses it).  Non-interactive invocations (e.g. inside `$(...)')
run the plain external command."
  (if (not (eshell-interactive-output-p))
      (apply #'eshell-external-command "android-release" args)
    (let ((eshell-buf (current-buffer)))
      (apply #'eshell-exec-visual "android-release" args)
      ;; `eshell-exec-visual' has switched the selected window to the fresh
      ;; terminal buffer; register the exit hand-off there.
      (let ((tbuf (window-buffer (selected-window))))
        (when (buffer-live-p tbuf)
          (with-current-buffer tbuf
            (add-hook 'ghostel-exit-functions
                      (lambda (_buf event)
                        (my/android-release--report eshell-buf event))
                      nil t)))))))

;; Machine-local PATH: this config is shared across machines via the forge
;; repo.  Eshell derives its command-search path from `exec-path' and the
;; PATH env var (unlike Ghostel, which runs a login shell that inherits
;; /opt/homebrew/bin already), so on macOS we add Homebrew's prefix to
;; both.  Gate on `system-type', not a hostname: any macOS host with
;; Homebrew puts it at /opt/homebrew/bin (Apple Silicon) and needs this.
(when (and (eq system-type 'darwin)
           (file-directory-p "/opt/homebrew/bin"))
  (add-to-list 'exec-path "/opt/homebrew/bin")
  (setenv "PATH" (concat "/opt/homebrew/bin:" (getenv "PATH"))))

;; `~/.local/bin' is the standard install location for per-user CLI tools
;; (uv/pipx/cargo/etc.) on both macOS and Linux.  Add it to `exec-path' so
;; Emacs itself can find them — this matters for `ghostel-exec' (used by
;; `SPC d p' to launch vplay), which resolves bare program names via
;; `executable-find' on `exec-path' rather than spawning a login shell.
(let ((dir (expand-file-name "~/.local/bin")))
  (when (file-directory-p dir)
    (add-to-list 'exec-path dir)
    (setenv "PATH" (concat dir ":" (getenv "PATH")))))

;; `scripts/bin' holds this repo's own CLI helpers. Add it to `exec-path'
;; and PATH the same way as `~/.local/bin' above, so eshell can find them
;; by bare name regardless of which machine/checkout this config runs on.
(let ((dir (expand-file-name "~/code/example/scripts/bin")))
  (when (file-directory-p dir)
    (add-to-list 'exec-path dir)
    (setenv "PATH" (concat dir ":" (getenv "PATH")))))

;;; --- `e': open files (find-file) ----------------------------------------
;; `alias e find-file $1' breaks two things: `$*'/`$1' forwarding bundles
;; args into a list for Lisp targets (see learnings/eshell-alias-forwards-
;; args-as-list-to-lisp.md), and alias names are treated as external commands
;; during completion, which sets `pcomplete-remote-file-ignore' and disables
;; TRAMP tab completion.  `eshell/e' fixes both — same as typing `find-file'.
(declare-function find-file "files" (filename))

(defun eshell/e (&rest args)
  "Open each file in ARGS with `find-file'."
  (mapc #'find-file args))

;;; --- TRAMP shorthands: `m:path' -> `/ssh:m:path' ------------------------
;; Typing `/ssh:m:' at every prompt is tedious.  `my/eshell-tramp-shorthands'
;; maps a short prefix to a full TRAMP prefix; `my/eshell-expand-tramp-arg'
;; rewrites a leading `NAME:' on any argument.  The advice sits on
;; `eshell-named-command' — the single dispatch point every plain command
;; flows through — so `cd m:code', `e m:etc/foo', `ls m:code', `cp m:a b'
;; all expand the same way, while local paths (no matching prefix) pass
;; through untouched.  Only the argument list is rewritten, never the
;; command name.  Kept to eshell (not a global file-name-handler) so it
;; can't surprise find-file/dired or clash with DOS-style `c:' paths.
(defvar my/eshell-tramp-shorthands
  '(("m" . "/ssh:m:"))
  "Alist of (SHORTHAND . TRAMP-PREFIX).
A leading `SHORTHAND:' on an eshell path argument expands to TRAMP-PREFIX.")

(defun my/eshell-expand-tramp-arg (arg)
  "Expand a leading `NAME:' shorthand in ARG per `my/eshell-tramp-shorthands'.
Return ARG unchanged when it is not a string or matches no shorthand."
  (if (stringp arg)
      (let ((hit (seq-find
                  (lambda (pair)
                    (string-prefix-p (concat (car pair) ":") arg))
                  my/eshell-tramp-shorthands)))
        (if hit
            (concat (cdr hit) (substring arg (1+ (length (car hit)))))
          arg))
    arg))

(defun my/eshell-expand-named-command-args (call-args)
  "Filter args to `eshell-named-command': expand shorthands in the arg list.
CALL-ARGS is (COMMAND ARGS).  Only ARGS (a list) is rewritten; COMMAND —
the command name — is left alone."
  (if (cdr call-args)
      (list (car call-args)
            (mapcar #'my/eshell-expand-tramp-arg (cadr call-args)))
    call-args))

(declare-function eshell-named-command "esh-cmd" (command &optional args))
(with-eval-after-load 'esh-cmd
  (advice-add 'eshell-named-command :filter-args
              #'my/eshell-expand-named-command-args))

;; The advice above expands shorthands at *run* time, on the dispatch path.
;; TAB completion never reaches that path — eshell binds TAB to
;; `completion-at-point', whose file-name completion (pcomplete) treats
;; `m:etc/foo' as a local file that doesn't exist and offers nothing.  So a
;; second, parallel mechanism is needed for *completion* time: a
;; completion-at-point function that recognises the same `NAME:' prefix,
;; completes the path over TRAMP, and hands candidates back in the short
;; form so the prefix stays terse on the command line.
;;
;; It works by wrapping `completion-file-name-table' (which already knows how
;; to list a remote directory via TRAMP) in a table that rewrites the buffer
;; string's `NAME:' head to the full TRAMP prefix before completing, then
;; maps the field boundary and any completed common-prefix back to `NAME:'.
;; Candidate lists need no mapping: they are just the final path segment,
;; which is identical on both sides of the rewrite.
(defvar completion-file-name-table)
(defun my/eshell-tramp-shorthand-table (short prefix)
  "Return a completion table completing a `SHORT:' path via TRAMP PREFIX.
The completed string starts with `SHORT:' (e.g. \"m:\"); internally it is
rewritten to PREFIX (e.g. \"/ssh:m:\") and completed by
`completion-file-name-table', with field boundaries and the completed
common prefix mapped back to the short form."
  (let* ((head (concat short ":"))              ; "m:"
         (skip (length head))                   ; chars to drop before the path
         (delta (- (length prefix) skip)))      ; buffer<->TRAMP offset shift
    (lambda (string pred action)
      (let ((tstring (concat prefix (substring string skip))))
        (cond
         ((eq action 'metadata)
          '(metadata (category . file)))
         ((eq (car-safe action) 'boundaries)
          (let ((bnd (completion-boundaries
                      tstring #'completion-file-name-table pred (cdr action))))
            ;; START is an offset into TSTRING; shift it back into STRING.
            (cons 'boundaries (cons (- (car bnd) delta) (cdr bnd)))))
         ((null action)                          ; try-completion
          (let ((res (try-completion tstring #'completion-file-name-table pred)))
            (if (stringp res)
                (concat head (substring res (length prefix)))
              res)))
         ((eq action t)                          ; all-completions
          (all-completions tstring #'completion-file-name-table pred))
         ((eq action 'lambda)                    ; test-completion
          (test-completion tstring #'completion-file-name-table pred)))))))

(defun my/eshell-tramp-shorthand-capf ()
  "Complete a `NAME:path' TRAMP shorthand at point.
Shorthands come from `my/eshell-tramp-shorthands'.  Return nil (so ordinary
completion runs) when the argument at point has no matching prefix."
  (let* ((end (point))
         (beg (save-excursion (skip-chars-backward "^ \t\n") (point)))
         (text (buffer-substring-no-properties beg end))
         (hit (seq-find
               (lambda (pair)
                 (string-prefix-p (concat (car pair) ":") text))
               my/eshell-tramp-shorthands)))
    (when hit
      (list beg end
            (my/eshell-tramp-shorthand-table (car hit) (cdr hit))))))

(add-hook 'eshell-mode-hook
          (lambda ()
            (add-hook 'completion-at-point-functions
                      #'my/eshell-tramp-shorthand-capf nil t)))

;;; --- auto-ls after cd ---------------------------------------------------
;; Built-in em-dirs option: after every successful cd (plain `cd', `cd -',
;; pushd, and the zoxide `j'/`ji' jumps below), eshell runs `ls' so each new
;; directory lists itself without typing it.  Extra args to cd are passed
;; through to ls (`cd /etc -a' lists /etc with dotfiles).  A failed cd
;; changes nothing, so nothing is listed.
(setq eshell-list-files-after-cd t)

;;; --- zoxide: frequency-ranked directory jumping -------------------------
;; zoxide.el wraps the `zoxide' binary (installed via Homebrew on the
;; traveller — see the host's secret provisioning).  Two eshell commands mirror the
;; zsh setup (`j' = jump, `ji' = interactive picker), and every cd silently
;; records the new directory in a background process.  Installed via `:ensure'
;; from MELPA; the eshell wiring uses `with-eval-after-load' + an explicit
;; `require' rather than `use-package ... :after eshell :config', which never
;; loads the package — see learnings/ghostel-eshell-visual-command-routing.md.
(use-package zoxide
  :ensure t)

(defun my/zoxide-track-directory ()
  "Record `default-directory' with `zoxide add' as a fire-and-forget process.

`zoxide-add' (from zoxide.el) shells out synchronously and would block the
prompt on every cd, so we call the binary directly via `start-process' with
no output buffer — truly asynchronous and silent."
  (when (and (executable-find "zoxide")
             (file-directory-p default-directory))
    (let ((proc (start-process "zoxide-add" nil "zoxide" "add"
                               (expand-file-name default-directory))))
      (set-process-sentinel proc #'ignore)
      (set-process-query-on-exit-flag proc nil))))

(defun eshell/j (&rest args)
  "Jump to the highest-ranked directory matching ARGS via zoxide.

Typing `j' at the eshell prompt calls this (eshell resolves `eshell/<cmd>'
as the command <cmd>).  With ARGS, jump to zoxide's single best match;
with none, jump to the overall highest-ranked directory."
  (let* ((match
          (if (null args)
              ;; `--list' prints all entries best-first; take the top one.
              (car (split-string
                    (shell-command-to-string "zoxide query --list 2>/dev/null")
                    "\n" t))
            (string-trim
             (shell-command-to-string
              (format "zoxide query %s 2>/dev/null"
                      (mapconcat #'shell-quote-argument args " ")))))))
    (unless (or (null match) (string-empty-p match))
      (eshell/cd match))))

(defun eshell/ji (&optional query)
  "Interactively pick a directory from zoxide's database and jump to it.

fzf (used by `ji' in zsh) is a full-screen TUI and can't render inside
eshell, so this prompts via Emacs' own `completing-read', which pairs
with vertico + orderless for vertical fuzzy picking.  Candidates
come straight from `zoxide query --list' — zoxide.el's `zoxide-open-with'
was surfacing non-zoxide paths."
  (let* ((candidates
          (split-string
           (shell-command-to-string "zoxide query --list 2>/dev/null")
           "\n" t))
         (dir (when candidates
                (completing-read "zoxide: " candidates nil t query))))
    (unless (or (null dir) (string-empty-p dir))
      (eshell/cd dir))))

(with-eval-after-load 'eshell
  (require 'zoxide)
  (add-hook 'eshell-directory-change-hook #'my/zoxide-track-directory))

;;; --- No trailing space after tab completion ------------------------------
;; `pcomplete-default-exit-function' unconditionally inserts
;; `pcomplete-termination-string' (a space, by default) after any unique
;; completion. `pcomplete-suffix-list', which used to suppress that for
;; path-like completions ending in "/" or ":", is obsolete and ignored by
;; the `completion-at-point' path eshell actually uses (`em-cmpl.el').
;; Blanking the termination string in eshell buffers means completing one
;; path segment lands the cursor right after it, ready to keep completing
;; the next segment, instead of needing a backspace each time.
(defvar pcomplete-termination-string)
(add-hook 'eshell-mode-hook
          (lambda () (setq-local pcomplete-termination-string "")))

;;; --- Substring file-name completion -------------------------------------
;; Default completion styles only match at the start of a name, so
;; `cd compatible-har<TAB>' can never reach a directory named
;; `260827-example-compatible-hardware'.  Eshell TAB runs
;; `completion-at-point' on pcomplete's file-name table, which honors
;; `completion-styles': appending the `substring' style (after the
;; defaults, so prefix matching still wins when it hits) lets TAB match
;; a unique substring anywhere in the final path segment.  Buffer-local
;; so the minibuffer's own completion behavior is untouched.  The list is
;; spelled out (Emacs's stock default + substring) rather than built from
;; `default-value': the global default is now (orderless basic), and
;; orderless in TAB completion never inserts a common prefix.
(add-hook 'eshell-mode-hook
          (lambda ()
            (setq-local completion-styles
                        '(basic partial-completion emacs22 substring))))

;;; --- rsync: remote `host:path' tab completion ---------------------------
;; zsh's `_rsync' completes paths on the far end of an ssh connection.
;; Eshell's pcomplete has no rule for rsync, so a remote argument like
;; `mainframe:/et<c>' just beeps.  rsync spells a remote as `host:path',
;; which is exactly TRAMP's `/ssh:host:path' with the leading `/ssh:'
;; stripped — so we hand the path to TRAMP and let the existing ssh/agent
;; plumbing list the remote directory.  Candidates are returned in rsync's
;; own `host:' notation; any argument without that marker falls through to
;; ordinary local file completion.
(declare-function pcomplete-arg                    "pcomplete" (&optional index offset))
(declare-function pcomplete-here                   "pcomplete" (&optional form stub paring form-only))
(declare-function pcomplete-from-help              "pcmpl-unix" (&optional command))
(declare-function pcomplete-entries                "pcomplete" (&optional regexp predicate))
(declare-function file-attribute-type              "files")

(defvar my/pcomplete-rsync-connection-timeout 6
  "Seconds to wait for a bare SSH login session before giving up.
`tramp-connection-timeout' does NOT bound this: TRAMP's shell-prompt
wait is a synchronous C-level read that ignores Lisp timers entirely,
so a host whose login shell never produces a prompt (e.g. a shell
that execs into something needing a real tty — see
learnings/eshell-pcomplete-remote-rsync-via-tramp.md) hangs Emacs
solid no matter what `tramp-connection-timeout' is set to. Instead we
pre-flight the host with a plain (non-TRAMP) subprocess, polling
`accept-process-output' against a hard deadline and killing it if
exceeded — that poll loop reliably respects the deadline because nothing
here is inside TRAMP's synchronous wait.")

(defvar my/pcomplete-rsync-responsive-cache (make-hash-table :test #'equal)
  "Host -> (verdict . probed-at-time) cache for
`my/pcomplete-rsync-host-responsive-p'.")

(defvar my/pcomplete-rsync-cache-ttl 60
  "Seconds a cached liveness verdict stays valid.")

(defun my/pcomplete-rsync-host-responsive-p (host)
  "Non-blocking check that a bare SSH login session to HOST comes up.
Spawns `ssh HOST' with no remote command (mirroring how TRAMP opens
its login session) and polls for it to exit within
`my/pcomplete-rsync-connection-timeout' seconds. Returns t if it exits
in time, nil if it has to be killed after the deadline. Cached for
`my/pcomplete-rsync-cache-ttl' seconds per host so repeated TAB presses
don't re-probe every time.

Uses :connection-type \\='pipe explicitly: `process-connection-type'
defaults to t (a pty) for interactive Lisp, and a local pty here makes
`ssh' behave as if run from a real terminal — it drags the remote into
a full interactive login shell (MOTD, colored prompt) that never reads
our `process-send-eof', hanging every probe for the full timeout
regardless of the remote's actual responsiveness."
  (let ((cached (gethash host my/pcomplete-rsync-responsive-cache)))
    (if (and cached (< (- (float-time) (cdr cached)) my/pcomplete-rsync-cache-ttl))
        (car cached)
      (let* ((proc (make-process :name "rsync-tramp-probe" :buffer nil :noquery t
                                  :connection-type 'pipe
                                  :command (list "ssh" "-o" "BatchMode=yes"
                                                 "-o" (format "ConnectTimeout=%d"
                                                              my/pcomplete-rsync-connection-timeout)
                                                 "-o" "ControlMaster=no" host)))
             (deadline (+ (float-time) my/pcomplete-rsync-connection-timeout))
             responsive)
        (process-send-eof proc)
        (while (and (process-live-p proc) (< (float-time) deadline))
          (accept-process-output proc 0.2))
        (setq responsive (not (process-live-p proc)))
        (unless responsive
          (kill-process proc)
          (message "rsync completion: %s's login shell didn't respond in %ds, skipping remote completion"
                   host my/pcomplete-rsync-connection-timeout))
        (puthash host (cons responsive (float-time)) my/pcomplete-rsync-responsive-cache)
        responsive))))

(defun my/pcomplete-rsync-arg ()
  "Candidates for the rsync argument currently being completed.
A `[user@]host:path' marker switches to remote completion over SSH
(TRAMP); otherwise this returns `pcomplete-entries' so local sources
and destinations complete as usual."
  (let ((stub (pcomplete-arg)))
    (if (string-match "\\`\\(\\(?:[^@:/ \t]+@\\)?[^@:/ \t]+\\):\\(.*\\)\\'" stub)
        (let* ((host (match-string 1 stub))
               (path (match-string 2 stub))
               (dir   (if (string-empty-p path) ""
                        (file-name-directory path)))
               (listdir (concat "/ssh:" host ":" dir))
               out)
          (when (my/pcomplete-rsync-host-responsive-p host)
            (dolist (entry (condition-case err
                               (directory-files-and-attributes listdir)
                             (error
                              (message "rsync completion: %s unreachable (%s)"
                                       host (error-message-string err))
                              nil)))
              (let ((name (car entry))
                    (attrs (cdr entry)))
                (unless (member name '("." ".."))
                  (push (concat host ":" dir name
                                (and (eq t (file-attribute-type attrs)) "/"))
                        out)))))
          (nreverse out))
      (pcomplete-entries))))

;;;###autoload
(defun pcomplete/rsync ()
  "Eshell/pcomplete completion for `rsync'.
Remote `host:path' arguments (source or destination) complete over
SSH via TRAMP, matching the tab-completion zsh's `_rsync' gives.
Flags complete from `rsync --help'."
  (while
      (if (string-prefix-p "-" (pcomplete-arg))
          (pcomplete-here (pcomplete-from-help "rsync --help"))
        (pcomplete-here (my/pcomplete-rsync-arg)))))

;;; --- rsync: run with `host:path' (undo the TRAMP shorthand) -------------
;; Eshell resolves `eshell/<cmd>' before the external binary, so this
;; intercepts `rsync'.  It runs *after* the shorthand advice on
;; `eshell-named-command' (`m:' -> `/ssh:m:'), so by the time the builtin
;; receives its arguments every remote source/dest has already become a
;; full TRAMP string (`/ssh:m:/path/to/media/x.mp4') — exactly the form rsync
;; cannot read (its original "No such file or directory" error).  Stripping
;; the leading `/method:host:' back to `host:' hands rsync its own
;; ssh-host-alias syntax, while local paths and flags pass through
;; unchanged.  `eshell-external-command' runs the real binary through
;; eshell's normal process machinery, so the live `--progress' bar and
;; `--partial' resume behave just as in a plain shell.
;;
;; This closes the loop the pcomplete section above opened: completion
;; (`pcomplete/rsync') emits `host:' notation, the shorthand expands it to
;; `/ssh:host:' on the run path, and this reverses it again so rsync sees
;; `host:' end-to-end.  See
;; learnings/eshell-pcomplete-remote-rsync-via-tramp.md for the
;; completion side.
(declare-function eshell-external-command "esh-ext" (command args))

(defun eshell/rsync (&rest args)
  "Run the real rsync, undoing the TRAMP shorthand on remote args.
Strip a leading `/METHOD:HOST:' to `HOST:' so rsync gets `host:path'
(its ssh-host-alias syntax) instead of the `/ssh:host:path' form the
shorthand advice produced.  Local paths and flags are left alone.
Multi-hop `/ssh:host|user:' paths are left untouched (rsync can't
multi-hop anyway)."
  (require 'esh-ext)
  (let ((clean
         (mapcar (lambda (a)
                   (replace-regexp-in-string
                    "\\`/\\([a-zA-Z0-9]+\\):\\([^:/|]+\\):" "\\2:" a))
                 args)))
    (eshell-external-command "rsync" clean)))

(provide 'eshell-conf)
;;; eshell-conf.el ends here
