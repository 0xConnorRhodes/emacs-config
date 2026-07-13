;;; magit-setup.el --- Magit Git client -*- lexical-binding: t; -*-
;;;
;;; Magit (https://magit.vc) is the canonical Emacs interface to Git.
;;; `use-package-always-defer' is set in package-setup, so Magit is
;;; autoloaded on first invocation of `magit-status' rather than loaded
;;; at startup.

(use-package magit
  :bind
  ;; Standard Magit entry points.  `C-x g' opens the status buffer for
  ;; the current repository; `C-x G' does the same but prompts for a
  ;; directory, useful when invoked from outside the repo tree.
  ("C-x g" . magit-status)
  ("C-x G" . magit-status-here))

(provide 'magit-setup)
