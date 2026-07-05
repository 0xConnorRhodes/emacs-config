;;; org-setup.el --- Org mode + notes-syncd coexistence -*- lexical-binding: t; -*-
;;;
;;; The notes-syncd daemon keeps ~/notes/*.org in sync with CouchDB in real
;;; time (bidirectional _changes longpoll + filesystem watch). For Emacs to
;;; coexist with it, two things matter:
;;;
;;;   1. global-auto-revert-mode — reloads buffers when the daemon writes a
;;;      remote change to disk (for buffers that are open but not dirty).
;;;   2. Lockfile detection — notes-syncd skips writing files whose `.#<name>`
;;;      Emacs lockfile exists (i.e. a buffer with unsaved changes), so an
;;;      active edit is never clobbered from underneath.
;;;
;;; Uses the built-in org-mode as shipped by emacs-plus — no external packages.

;;; --- auto-revert: this is what makes the daemon's writes appear ---------
(global-auto-revert-mode 1)
(setq auto-revert-verbose nil
      auto-revert-interval 1)                  ; re-check every second

;;; --- org-mode ------------------------------------------------------------
(setq org-directory (expand-file-name "~/notes"))
(setq org-agenda-files (list org-directory))
(setq org-default-notes-file (expand-file-name "inbox.org" org-directory))

(setq org-startup-indented nil                
      org-startup-folded 'showeverything
      org-pretty-entities t
      org-hide-leading-stars nil
      org-adapt-indentation nil
      org-blank-before-new-entry '((heading . nil) (plain-list-item . nil))
      org-catch-invisible-edits 'show-and-error)

(add-hook 'org-mode-hook #'visual-line-mode)
(add-hook 'org-mode-hook (lambda () (setq line-spacing 0.15)))

(provide 'org-setup)
