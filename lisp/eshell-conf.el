;;; eshell-conf.el --- Eshell configuration -*- lexical-binding: t; -*-
;;;
;;; Centralizes eshell customization. More will be added here over time
;;; (prompt, plan-files, etc.).
;;;
;;; Eshell is the primary shell (opened via `SPC t').  Full-screen TUI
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
(declare-function ghostel-eshell-visual-command-mode "ghostel-eshell"
                  (&optional arg))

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
;; `eshell-destroy-buffer-when-process-dies' makes Ghostel's visual-command
;; buffer close when the app quits instead of lingering on `[Process
;; exited]'.  ghostel-eshell--exec-visual copies this value into the
;; buffer-local `ghostel-kill-buffer-on-exit', and ghostel's exit sentinel
;; then kills the buffer when it's non-nil.
(with-eval-after-load 'em-term
  (add-to-list 'eshell-visual-commands "opencode")
  (setq eshell-destroy-buffer-when-process-dies t))

;; Machine-local PATH: this config is shared across machines via the forge
;; repo, but only `mac.lan' has Homebrew at /opt/homebrew/bin.  Eshell
;; derives its command-search path from `exec-path' and the PATH env var,
;; so update both — and only on this host.
(when (string= (system-name) "mac.lan")
  (add-to-list 'exec-path "/opt/homebrew/bin")
  (setenv "PATH" (concat "/opt/homebrew/bin:" (getenv "PATH"))))

(provide 'eshell-conf)
;;; eshell-conf.el ends here
