;;; org-setup.el --- Org mode config -*- lexical-binding: t; -*-
;;;
;;; Org-specific settings only. File-handling concerns (autosave, backups,
;;; auto-revert, notes-syncd coexistence) live in `files-setup.el' so they
;;; clearly apply to all file types, not just org.
;;;
;;; Uses the built-in org-mode as shipped by emacs-plus — no external packages.

;;; --- auto-revert: reloads buffers when notes-syncd writes to disk -------
(use-package autorevert
  :ensure nil
  :custom
  (auto-revert-verbose nil)
  (auto-revert-interval 2)            ; re-check every 2s
  :hook (after-init . global-auto-revert-mode))

;;; --- org-mode ------------------------------------------------------------
(use-package org
  :ensure nil
  :custom
  (org-directory (expand-file-name "~/notes"))
  (org-agenda-files (list org-directory))
  (org-default-notes-file (expand-file-name "inbox.org" org-directory))
  (org-startup-indented nil)
  (org-startup-folded 'showeverything)
  (org-pretty-entities t)
  (org-hide-leading-stars nil)
  (org-adapt-indentation nil)
  (org-blank-before-new-entry '((heading . nil) (plain-list-item . nil)))
  (org-catch-invisible-edits 'show-and-error)
  :hook
  (org-mode . visual-line-mode)
  (org-mode . (lambda () (setq line-spacing 0.15))))

(provide 'org-setup)
