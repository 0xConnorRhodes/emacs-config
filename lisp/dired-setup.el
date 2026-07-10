;;; dired-setup.el --- Dired + Dirvish file manager -*- lexical-binding: t; -*-
;;;
;;; Dirvish (https://github.com/alexluigit/dirvish) is a polished Dired
;;; overlay: a full-frame layout with a live file-preview pane, inline file
;;; attributes (icons, vc state, file time/size), and transient-powered
;;; menus for sorting, marking, and version control.  Turning on
;;; `dirvish-override-dired-mode' routes every Dired entry point (dired,
;;; dired-jump, find-file on a directory, ...) through a Dirvish session,
;;; so Dired and Dirvish are configured together here.

;; Tell the byte/native compiler about dirvish's function and variables
;; without requiring dirvish at compile time (installed by package.el into
;; elpa/, which is not on `load-path' during batch compilation).  The
;; actual runtime load is driven by the (use-package dirvish) form below.
(declare-function dirvish-override-dired-mode "dirvish")
(declare-function dirvish-curr              "dirvish")
(declare-function dirvish-layout-toggle     "dirvish")
(declare-function dv-curr-layout            "dirvish")
(declare-function meow-line  "meow-command")
(declare-function meow-left "meow-command")
(declare-function dired-find-file     "dired")
(declare-function dired-up-directory  "dired")
(declare-function dired-noselect      "dired")
(defvar dirvish-attributes)
(defvar dirvish-side-attributes)
(defvar dirvish-mode-line-format)
(defvar dirvish-mode-line-bar-image-width)
(defvar dirvish-large-directory-threshold)
(defvar dirvish-default-layout)
(defvar dirvish-mode-map)

;;; --- GNU ls on macOS -------------------------------------------------------
;; Dirvish's recommended `dired-listing-switches' use GNU coreutils long
;; options (--group-directories-first, --human-readable, --no-group) that
;; BSD ls (the macOS default) rejects.  If `gls' is on PATH (Homebrew
;; `coreutils' or nix), point `insert-directory-program' at it and use the
;; full GNU switch set; otherwise fall back to plain `-Al' so listing still
;; works on a stock macOS Emacs.
(defvar me/gls-available (executable-find "gls")
  "Non-nil when GNU ls (`gls') is on PATH.")

(when me/gls-available
  (setq insert-directory-program "gls"))

;;; --- Dired (built-in) ------------------------------------------------------
;; `dired' is a built-in feature, so :custom / :config apply immediately.
(use-package dired
  :ensure nil
  :custom
  (dired-listing-switches
   (if me/gls-available
       "-l --almost-all --human-readable --group-directories-first --no-group"
     "-Al"))
  ;; Reuse a single Dired buffer instead of stacking one per directory.
  (dired-kill-when-opening-new-dired-buffer t)
  :config
  ;; `dired-find-alternate-file' is disabled by default; enable it so a
  ;; directory can be opened in-place (and so `dirvish-side' can close on
  ;; open).
  (put 'dired-find-alternate-file 'disabled nil))

;;; --- nerd-icons (icon backend for Dirvish) ---------------------------------
;; Provides the `nerd-icons' attribute used below.  After first install run
;; `M-x nerd-icons-install-fonts' once so the icon glyphs render.
(use-package nerd-icons)

;;; --- ijkl motion helpers (yazi/ranger-style) -------------------------------
;; Dired/Dirvish buffers live in Meow's motion state (Meow falls back to
;; motion state for any mode whose a-z keys aren't self-insert).  Motion
;; state swallows unbound keys via `[t]' with higher precedence than
;; `dirvish-mode-map' (see learnings/meow-state-keymaps-swallow-unbound-keys.md),
;; so the ijkl binds live in `meow-motion-state-keymap' (keybinds.el) and
;; dispatch through these dired-aware commands.  `i'/`k' already do up/down
;; via `meow-prev'/`meow-next', so only `l' (descend) and `j' (parent) need
;; wrappers.
(defun me/dired-enter ()
  "Open file or descend into directory under point.
Meow motion-state `l' for Dired/Dirvish.  Falls back to `meow-line'
in other motion-state modes (help, proced, ...)."
  (interactive)
  (if (derived-mode-p 'dired-mode)
      (dired-find-file)
    (call-interactively #'meow-line)))

(defun me/dired-up ()
  "Go to parent directory (yazi/ranger-style `j').
Falls back to `meow-left' in non-Dired motion-state modes."
  (interactive)
  (if (derived-mode-p 'dired-mode)
      (dired-up-directory)
    (call-interactively #'meow-left)))

(defun me/dirvish-build-layout-h (_path type)
  "Build the parent/preview layout on first Dired entry in a session.
Dirvish only builds the multi-pane layout automatically when entered
via `dirvish'/`dirvish-dwim'; opening through plain `dired' or
`dired-jump' creates a session (via `dirvish-dired-noselect-a') with
no layout, so `dirvish-default-layout' has no visible effect on that
path.  This hook fires after every entry is registered and calls
`dirvish-layout-toggle' once per session (guarded by `dv-curr-layout'
so navigation within the session doesn't rebuild).

The `(one-window-p)' guard mirrors `dirvish-dwim': the layout build
calls `delete-other-windows', so only go full-frame when there are no
other windows to destroy.  In a split, you get a plain single-pane
dired instead.  Call `dirvish' or `dirvish-layout-toggle' explicitly
to force the multi-pane view regardless."
  (when (and (eq type 'dired)
             (bound-and-true-p dirvish-default-layout)
             (one-window-p))
    (when-let* ((dv (dirvish-curr)))
      (unless (dv-curr-layout dv)
        (dirvish-layout-toggle)))))

(defun me/dirvish-dired-dp-clean (file _ext _pw _dv)
  "Directory preview showing only filenames.
Overrides dirvish's built-in `dirvish-dired-dp', which runs
`dired-noselect' in a `-Q' batch Emacs where dired appends `--dired'
and `-N' flags the ls binary may reject.  This version runs `ls -1A'
directly as a shell command (dirvish--make-proc detects a string-list
form and runs it verbatim), producing a clean filenames-only listing.

Local directories invoke the ls binary directly (fast, no batch Emacs).
Remote (TRAMP) directories can't use a local binary, so they fall back
to `dired-noselect' with `dired-use-ls-dired' nil (uses ls-lisp, which
needs no `--dired')."
  (when (file-directory-p file)
    (if (file-remote-p file)
        `(dired . (let ((dired-use-ls-dired nil)
                        (dired-listing-switches "-A"))
                     (with-current-buffer (dired-noselect ,file)
                       (message "\n%s" (buffer-string)))))
      (let ((ls-bin (if me/gls-available "gls" "ls")))
        `(dired . (,ls-bin
                   ,@(if me/gls-available
                         '("-1A" "--group-directories-first")
                       '("-1A"))
                   ,file))))))

;;; --- Dirvish ---------------------------------------------------------------
(use-package dirvish
  :init
  ;; Route every Dired entry point through a Dirvish session.
  (dirvish-override-dired-mode)
  :custom
  ;; Yazi/ranger-style full-frame layout: PARENT | CURRENT | PREVIEW.
  ;; Recipe is (DEPTH MAX-PARENT-WIDTH PREVIEW-WIDTH) as fractions of the
  ;; frame; DEPTH=1 shows one parent-directory column so navigation is
  ;; always in context.
  (dirvish-default-layout '(1 0.12 0.42))
  ;; `dirvish-quick-access' jump targets, keyed by a single letter.
  (dirvish-quick-access-entries
   '(("h" "~//"                    "Home")
     ("f" "~/code/example/"          "Forge")
     ("n" "~/notes/"               "Notes")
     ("d" "~/Downloads/"           "Downloads")
     ("e" "~/.config/"             "Dotfiles")))
  :config
  ;; Inline attributes per file.  The order matters for some attributes; see
  ;; the Dirvish CUSTOMIZING doc.  `dirvish-side-attributes' is the lighter
  ;; set used in the side pane.
  (setq dirvish-attributes
        '(vc-state subtree-state nerd-icons collapse file-time file-size)
        dirvish-side-attributes
        '(vc-state nerd-icons collapse file-size))
  ;; Mode-line segments; hide the leading bar image for a quieter UI that
  ;; matches the rest of the config.
  (setq dirvish-mode-line-format
        '(:left (sort symlink) :right (omit yank index))
        dirvish-mode-line-bar-image-width 0)
  ;; Open very large directories (20k+ files) asynchronously with `fd' so
  ;; Emacs stays responsive.  No-op if `fd' isn't installed; Dirvish falls
  ;; back to `ls' in that case.
  (setq dirvish-large-directory-threshold 20000)
  ;; Build the multi-pane layout on every Dired entry, not just when
  ;; entering via `dirvish' (plain `dired'/`dired-jump' otherwise skip it).
  (add-hook 'dirvish-find-entry-hook #'me/dirvish-build-layout-h)
  ;; Directory previews: show only filenames, not permissions/times/sizes.
  ;; Overrides the built-in `dirvish-dired-dp' which reuses the main `-l' switches.
  (defalias 'dirvish-dired-dp #'me/dirvish-dired-dp-clean)
  :bind
  ;; Dirvish inherits `dired-mode-map', so these apply in every Dired
  ;; buffer.  The ijkl motion keys (i/k/j/l) are bound in
  ;; `meow-motion-state-keymap' from keybinds.el and dispatch through
  ;; `me/dired-enter'/`me/dired-up'; they are intentionally NOT repeated
  ;; here since Meow's motion-state keymap has higher precedence.
  (:map dirvish-mode-map
        ("?"   . dirvish-dispatch)          ; cheatsheet / dispatch menu
        ("a"   . dirvish-setup-menu)        ; toggle attributes live
        ("o"   . dirvish-quick-access)      ; jump to preset dirs
        ("s"   . dirvish-quicksort)         ; sort criteria
        ("*"   . dirvish-mark-menu)
        ("TAB" . dirvish-subtree-toggle)    ; expand dir inline
        ("M-f" . dirvish-history-go-forward)
        ("M-b" . dirvish-history-go-backward)))

(provide 'dired-setup)
