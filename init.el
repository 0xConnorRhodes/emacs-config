;;; init.el --- entry point -*- lexical-binding: t; -*-
;;;
;;; Loads the package.el bootstrap + use-package setup, sets core editor UI/file
;;; defaults, then loads feature modules from lisp/ (org-setup, keybinds).

;;; --- modules -------------------------------------------------------------
(add-to-list 'load-path (expand-file-name "lisp/" user-emacs-directory))
(add-to-list 'load-path (expand-file-name "lisp/org/" user-emacs-directory))
(add-to-list 'load-path (expand-file-name "lisp/browsel/" user-emacs-directory))
(require 'package-setup)

;;; --- core editor / UI defaults ------------------------------------------
;; `emacs' is a built-in feature: always already loaded, so :custom and
;; :config apply immediately. Mode activations are deferred to after-init
;; so they don't run during early startup.
  (use-package emacs
  :ensure nil
  :custom
  (inhibit-startup-screen t)
  (indent-tabs-mode nil)             ; spaces, not tabs (sets the default value)
  (vc-follow-symlinks t)             ; never prompt about Git-controlled symlinks, just follow
  :config
  (prefer-coding-system 'utf-8)
  (set-language-environment "UTF-8")
  (fido-vertical-mode 1)             ; built-in vertical minibuffer completion
  ;; No continuation arrows in the fringes when a line wraps (word-wrap /
  ;; truncate-lines nil).  The default `continuation' entry maps to the
  ;; left/right curly-arrow bitmaps shown at the frame edge on every wrapped
  ;; screen line; niling it leaves wrapping intact but removes the arrows.
  (setf (alist-get 'continuation fringe-indicator-alist) nil)
  :hook
  (after-init .
   (lambda ()
     (column-number-mode 1)
     (global-display-line-numbers-mode 1)
     (global-hl-line-mode 1)
     (show-paren-mode 1)
     (electric-pair-mode 1))))

;;; --- server ----------------------------------------------------------------
;; emacsclient needs the server (e.g. camdb review's `e' from eshell).
;; Guarded so config reloads and daemon mode don't double-start it.
(require 'server)
(unless (server-running-p) (server-start))

;;; --- theme ---------------------------------------------------------------
;; Per-theme override dispatcher — must load before any `load-theme' call
;; so the :around advice is in place. Looks for matching
;; `my-<theme>-overrides' in themes/ and auto-enables/disables as the user
;; switches base themes.
(require 'theme-setup)

;; ;; tokyonight-themes (xuchengpeng) — base theme. Not on MELPA, so install
;; ;; from GitHub via package-vc. Loading it triggers theme-setup's advice,
;; ;; which auto-loads my-tokyonight-moon-overrides on top.
(use-package tokyonight-themes
  :vc (:url "https://github.com/xuchengpeng/tokyonight-themes")
  :demand t
  :config
  (load-theme 'tokyonight-moon t))

;(load-theme 'modus-operandi-deuteranopia t)

;;; --- files ---------------------------------------------------------------
(use-package recentf
  :ensure nil
  :hook (after-init . recentf-mode)
  :custom (recentf-max-saved-items 60))

(use-package saveplace
  :ensure nil
  :hook (after-init . save-place-mode))

;;; --- frame font ----------------------------------------------------------
(add-to-list 'default-frame-alist '(font . "GeistMono Nerd Font 20"))

;;; --- feature modules -----------------------------------------------------
(require 'files-setup)
(require 'windows-setup)
(require 'org-setup)
(require 'dired-setup)
(require 'ibuffer-setup)
(require 'tramp-setup)
(require 'magit-setup)
(require 'markdown-setup)
(require 'nix-setup)
(require 'yaml-setup)
(require 'keybinds)
(require 'sessions-setup)
(require 'meow-tutor-ergo)
(require 'terminal)
(require 'api-key)
(require 'vplay)
(require 'abook)
(require 'pod)
(require 'pod2)
(require 'bongo-config)
(require 'eshell-conf)
(require 'devsession)
(require 'agent-messenger)
(require 'chat-with-file)
(require 'enlight-config)
(require 'dictation)
(require 'locked-mode)
(require 's2-storage)
(require 'browsel-setup)

;; Personal knobs (harness/model/build flags). Loaded LAST so it can
;; override the defcustom defaults defined above.  Lives at the config
;; root (not lisp/), so load by path rather than `require'.  Optional:
;; machines without it (mainframe) shouldn't error out of init.
(let ((user-options (expand-file-name "user-options.el" user-emacs-directory)))
  (when (file-exists-p user-options)
    (load-file user-options)))

;;; --- reload config -------------------------------------------------------
;; Force-reloads init.el plus every lisp/ module so edits anywhere in the
;; config are picked up without restarting Emacs. `load-file' bypasses the
;; `features' check, so modules that already `provide' themselves are still
;; re-evaluated (a plain `require' would skip them). `package-setup' is
;; safe to re-run: `package-initialize' is idempotent and
;; `package-refresh-contents' is guarded by the `unless
;; package-archive-contents' check, so a reload won't trigger a network
;; fetch.
;;
;; `defcustom' is the other trap. Its default initializer
;; (`custom-initialize-reset') writes the already-bound value back, so a
;; changed default (e.g. adding an entry to `me-devsession-dirs') stays
;; invisible until restart. After each module `load-file' we re-apply that
;; file's `defcustom' standard values unless Customize /
;; `customize-set-variable' already owns the symbol (`user-options.el' is
;; loaded after every module so those overrides still win).
(defvar me/init-has-loaded nil
  "Non-nil after init.el has been evaluated once in this Emacs session.
`me/reload-config' load-files init.el; on that second-and-later evaluation
the `require's are no-ops, so we force-load the modules listed below.")

(defconst me/reload-config-modules
  '(("files-setup" . "lisp/")
    ("windows-setup" . "lisp/")
    ("frame-setup" . "lisp/")
    ("org-setup" . "lisp/org/")
    ("dired-setup" . "lisp/")
    ("ibuffer-setup" . "lisp/")
    ("tramp-setup" . "lisp/")
    ("magit-setup" . "lisp/")
    ("markdown-setup" . "lisp/")
    ("nix-setup" . "lisp/")
    ("keybinds" . "lisp/")
    ("sessions-setup" . "lisp/")
    ("meow-tutor-ergo" . "lisp/")
    ("terminal" . "lisp/")
    ("vplay" . "lisp/")
    ("abook" . "lisp/")
    ("bongo-config" . "lisp/")
    ("devsession" . "lisp/")
    ("agent-messenger" . "lisp/")
    ("chat-with-file" . "lisp/")
    ("eshell-conf" . "lisp/")
    ("enlight-config" . "lisp/")
    ("dictation" . "lisp/")
    ("locked-mode" . "lisp/")
    ("s2-storage" . "lisp/")
    ("browsel-setup" . "lisp/")
    ;; browsel-setup does (require 'browsel-common), which is a no-op once
    ;; the feature is in `features' — so the defconst/defun updates never
    ;; land on reload. Force load-file the personal backends directly.
    ("browsel-common" . "lisp/browsel/")
    ("browsel-gemini" . "lisp/browsel/"))
  "Alist of (FEATURE . DIR) under `user-emacs-directory' to force-load on reload.")

(defun me/reload--file-defcustoms (file)
  "Return symbols defined by top-level `defcustom' forms in FILE."
  (with-temp-buffer
    (insert-file-contents file)
    (goto-char (point-min))
    (let (syms form)
      (condition-case nil
          (while t
            (setq form (read (current-buffer)))
            (when (eq (car-safe form) 'defcustom)
              (let ((sym (nth 1 form)))
                (when (symbolp sym)
                  (push sym syms)))))
        (end-of-file nil))
      (nreverse syms))))

(defun me/reload--reset-file-defcustoms (file)
  "Re-apply FILE's `defcustom' defaults that the user has not customized.
Skip symbols with a `saved-value' (Customize) or `customized-value'
(`customize-set-variable' / `user-options.el') so those overrides and any
runtime `customize-set-variable' keep winning. See `me/reload-config'."
  (dolist (sym (me/reload--file-defcustoms file))
    (when (and (custom-variable-p sym)
               (get sym 'standard-value)
               (not (get sym 'saved-value))
               (not (get sym 'customized-value)))
      (ignore-errors (custom-reevaluate-setting sym)))))

(defun me/reload--modules ()
  "Load-file every forge emacs module, resetting un-customized `defcustom's."
  (dolist (file me/reload-config-modules)
    (let ((path (expand-file-name (concat (cdr file) (car file) ".el")
                                 user-emacs-directory)))
      (load-file path)
      (me/reload--reset-file-defcustoms path))
    ;; user-options.el lives at the config root (not lisp/).
    (load-file (expand-file-name "user-options.el" user-emacs-directory))))

(defun me/reload-config ()
  "Reload init.el and the forge emacs config modules from lisp/."
  (interactive)
  (load-file (expand-file-name "init.el" user-emacs-directory))
  (message "Forge config reloaded."))

;; Interactive reload load-files this file in an already-running session
;; (`after-init-time' is set; batch init tests are `noninteractive'). The
;; `require's above are then no-ops, so force-load the modules. First
;; startup just records that init has run.
(if (or me/init-has-loaded (and after-init-time (not noninteractive)))
    (progn
      (setq me/init-has-loaded t)
      (me/reload--modules))
  (setq me/init-has-loaded t))
