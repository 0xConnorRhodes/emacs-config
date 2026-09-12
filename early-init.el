;;; early-init.el --- pre-init frame setup -*- lexical-binding: t; -*-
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

;; Transparent macOS title bar: blends with the editor background (e.g.
;; tokyonight-moon #222436) while `ns-appearance' dark keeps the traffic
;; lights rendered in color against the dark bg.
(add-to-list 'default-frame-alist '(ns-transparent-titlebar . t))
(add-to-list 'default-frame-alist '(ns-appearance . dark))

;; Always load the newest source: a stale .elc would otherwise shadow edits
;; to the hand-written lisp/*.el modules (e.g. an auto-save fix that never
;; takes effect until the .elc happens to be regenerated).
(setq load-prefer-newer t)

;; Redirect Customize's writes out of init.el into a dedicated file and
;; load it early so any saved customizations apply before init.el runs.
(setq custom-file (locate-user-emacs-file "custom-vars.el"))
(load custom-file 'noerror 'nomessage)

;; Restore saved window geometry before the initial frame is created, so the
;; first frame appears at the remembered size/position with no flicker.
(add-to-list 'load-path (expand-file-name "lisp/" user-emacs-directory))
(require 'frame-setup)
(me/restore-frame-state)
