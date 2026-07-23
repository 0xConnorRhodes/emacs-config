;;; init.el --- entry point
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

;;; --- theme ---------------------------------------------------------------
;; Per-theme override dispatcher — must load before any `load-theme' call
;; so the :around advice is in place. Looks for matching
;; `my-<theme>-overrides' in themes/ and auto-enables/disables as the user
;; switches base themes.
(require 'theme-setup)

;; tokyonight-themes (xuchengpeng) — base theme. Not on MELPA, so install
;; from GitHub via package-vc. Loading it triggers theme-setup's advice,
;; which auto-loads my-tokyonight-moon-overrides on top.
(use-package tokyonight-themes
  :vc (:url "https://github.com/xuchengpeng/tokyonight-themes")
  :demand t
  :config
  (load-theme 'tokyonight-moon t))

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
(require 'tramp-setup)
(require 'magit-setup)
(require 'keybinds)
(require 'sessions-setup)
(require 'meow-tutor-ergo)
(require 'terminal)
(require 'vplay)
(require 'abook)
(require 'pod)
(require 'eshell-conf)
(require 'devsession)
(require 'enlight-config)
(require 'dictation)
(require 'locked-mode)
(require 'browsel-setup)

;; Personal knobs (harness/model/build flags). Loaded LAST so it can
;; override the defcustom defaults defined above.  Lives at the config
;; root (not lisp/), so load by path rather than `require'.
(load-file (expand-file-name "custom-options.el" user-emacs-directory))

;;; --- reload config -------------------------------------------------------
;; Force-reloads init.el plus every lisp/ module so edits anywhere in the
;; config are picked up without restarting Emacs. `load-file' bypasses the
;; `features' check, so modules that already `provide' themselves are still
;; re-evaluated (a plain `require' would skip them). `package-setup' is
;; safe to re-run: `package-initialize' is idempotent and
;; `package-refresh-contents' is guarded by the `unless
;; package-archive-contents' check, so a reload won't trigger a network
;; fetch.
(defun me/reload-config ()
  "Reload init.el and the forge emacs config modules from lisp/."
  (interactive)
  (load-file (expand-file-name "init.el" user-emacs-directory))
  (dolist (file '(("files-setup" . "lisp/")
                  ("windows-setup" . "lisp/")
                  ("frame-setup" . "lisp/")
                  ("org-setup" . "lisp/org/")
                   ("dired-setup" . "lisp/")
                    ("tramp-setup" . "lisp/")
                    ("magit-setup" . "lisp/")
                   ("keybinds" . "lisp/")
                   ("sessions-setup" . "lisp/")
                   ("meow-tutor-ergo" . "lisp/")
                    ("terminal" . "lisp/")
                     ("vplay" . "lisp/")
                     ("abook" . "lisp/")
                     ("devsession" . "lisp/")
                     ("eshell-conf" . "lisp/")
                     ("enlight-config" . "lisp/")
                     ("dictation" . "lisp/")
                     ("locked-mode" . "lisp/")
                     ("browsel-setup" . "lisp/")
                     ;; browsel-setup does (require 'browsel-common), which is
                     ;; a no-op once the feature is in `features' — so the
                     ;; defconst/defun updates never land on reload.  Force
                     ;; load-file the personal backends directly.
                     ("browsel-common" . "lisp/browsel/")
                     ("browsel-gemini" . "lisp/browsel/")))
    (load-file (expand-file-name (concat (cdr file) (car file) ".el")
                                 user-emacs-directory))
    ;; custom-options.el lives at the config root (not lisp/).
    (load-file (expand-file-name "custom-options.el" user-emacs-directory)))
  (message "Forge config reloaded."))
(custom-set-variables
 ;; custom-set-variables was added by Custom.
 ;; If you edit it by hand, you could mess it up, so be careful.
 ;; Your init file should contain only one such instance.
 ;; If there is more than one, they won't work right.
 '(org-fold-catch-invisible-edits 'show-and-error nil nil "Customized with use-package org")
 '(package-selected-packages nil))
(custom-set-faces
 ;; custom-set-faces was added by Custom.
 ;; If you edit it by hand, you could mess it up, so be careful.
 ;; Your init file should contain only one such instance.
 ;; If there is more than one, they won't work right.
 )
