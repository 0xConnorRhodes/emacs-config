;;; early-init.el --- pre-init frame setup
;;;
;;; This code gets interpreted before the emacs GUI loads.
;;; Good for basic visual options so the GUI doesn't flicker from default
;;; to your options after opening.
;;;
;;; Frame chrome and fallback theme — runs before package.el or any package
;;; loads, so the first frame appears correctly without a flash.

;; Frame chrome — disable before GUI appears
(menu-bar-mode -1)
(tool-bar-mode -1)
(scroll-bar-mode -1)

;; Always load the newest source: a stale .elc would otherwise shadow edits
;; to the hand-written lisp/*.el modules (e.g. an auto-save fix that never
;; takes effect until the .elc happens to be regenerated).
(setq load-prefer-newer t)

;; Remove the title bar and force square corners
(add-to-list 'default-frame-alist '(undecorated . t))

;; Restore saved window geometry before the initial frame is created, so the
;; first frame appears at the remembered size/position with no flicker.
(add-to-list 'load-path (expand-file-name "lisp/" user-emacs-directory))
(require 'frame-setup)
(me/restore-frame-state)

;; Custom override themes live in configs/emacs/themes/ (symlinked into
;; ~/.emacs.d/themes/). Registered here so `load-theme' can find them by
;; name; the matching logic lives in lisp/theme-setup.el. The base theme
;; itself is loaded in init.el after package machinery is up.
(add-to-list 'custom-theme-load-path
             (expand-file-name "themes" user-emacs-directory))
