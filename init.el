;;; init.el --- entry point
;;;
;;; Loads the elpaca bootstrap + use-package setup, sets core editor UI/file
;;; defaults, then loads feature modules from lisp/ (org-setup, keybinds).

;;; --- modules -------------------------------------------------------------
(add-to-list 'load-path (expand-file-name "lisp/" user-emacs-directory))
(require 'elpaca-setup)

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
  :hook
  (after-init .
   (lambda ()
     (column-number-mode 1)
     (global-display-line-numbers-mode 1)
     (global-hl-line-mode 1)
     (show-paren-mode 1)
     (electric-pair-mode 1))))

;;; --- theme ---------------------------------------------------------------
;; tokyonight-themes (xuchengpeng) — overrides the modus-vivendi fallback
;; loaded in early-init.el. Not on MELPA, so install from GitHub directly.
;; :wait t blocks until the package is built so the theme loads on the
;; same run rather than after restart.
(use-package tokyonight-themes
  :ensure (:fetcher github :repo "xuchengpeng/tokyonight-themes" :wait t)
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
(require 'keybinds)
(require 'meow-tutor-ergo)
(require 'terminal)

;;; --- reload config -------------------------------------------------------
;; Force-reloads init.el plus every lisp/ module so edits anywhere in the
;; config are picked up without restarting Emacs. `load-file' bypasses the
;; `features' check, so modules that already `provide' themselves are still
;; re-evaluated (a plain `require' would skip them). `elpaca-setup' is
;; intentionally excluded: it bootstraps the package manager and re-running
;; it at runtime can wedge elpaca's queues. The tokyonight `:wait t' form
;; returns immediately at steady state but may briefly block if elpaca is
;; mid-install.
(defun me/reload-config ()
  "Reload init.el and the forge emacs config modules from lisp/."
  (interactive)
  (load-file (expand-file-name "init.el" user-emacs-directory))
  (dolist (file '("files-setup" "windows-setup" "org-setup" "keybinds" "meow-tutor-ergo" "terminal"))
    (load-file (expand-file-name (concat "lisp/" file ".el")
                                 user-emacs-directory)))
  (message "Forge config reloaded."))
