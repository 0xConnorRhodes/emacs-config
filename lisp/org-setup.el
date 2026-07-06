;;; org-setup.el --- Org mode + notes-syncd coexistence -*- lexical-binding: t; -*-
;;;
;;; The notes-syncd daemon keeps ~/notes/*.org in sync with CouchDB in real
;;; time (bidirectional _changes longpoll + filesystem watch). Emacs
;;; coexists with it as follows:
;;;
;;;   1. No auxiliary files. Backups (file~), auto-save files (#file#), and
;;;      lockfiles (.#file) are all disabled — the daemon watches only the
;;;      real file, and detects active editing by mtime (a file written
;;;      within the last ~3s is assumed to be mid-edit).
;;;   2. Auto-save to the real file. `auto-save-visited-mode' writes the
;;;      buffer to its visited file every few keystrokes / seconds of idle,
;;;      so disk always mirrors what's on screen — no manual C-x C-s needed.
;;;      This is what makes `create-lockfiles nil' safe: there is never a
;;;      long-lived dirty buffer for the daemon to clobber.
;;;   3. global-auto-revert-mode reloads buffers when the daemon writes a
;;;      remote change to disk (only for buffers that are clean, i.e. not
;;;      being actively edited).
;;;
;;; NOTE: do NOT set `auto-save-default' to nil — that disables the entire
;;; auto-save mechanism that `auto-save-visited-mode' depends on (verified:
;;; with it nil, autosave never fires). The #file# files are eliminated by
;;; `auto-save-visited-mode' itself, which sets buffer-auto-save-file-name
;;; to nil so no separate #file# is ever created.
;;;
;;; Uses the built-in org-mode as shipped by emacs-plus — no external packages.

;;; --- no auxiliary files + auto-save the visited file ---------------------
;; All three settings live in `files.el'; grouped here because they only
;; make sense together (see daemon-coexistence notes above).
(use-package files
  :ensure nil
  :custom
  (make-backup-files nil)             ; no file~, file.~N~
  (create-lockfiles nil)              ; no .#file lock symlinks
  (auto-save-interval 20)             ; save after ~20 chars of input
  (auto-save-timeout 2)               ; or 2s idle, whichever comes first
  :hook (after-init . auto-save-visited-mode))

;;; --- auto-revert: this is what makes the daemon's writes appear ---------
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
