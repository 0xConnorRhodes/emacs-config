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

;;; --- Meeting notes -------------------------------------------------------
;; SPC m t creates a new meeting note under ~/notes/mt as an org file,
;; adapted from the equivalent <leader>mt shortcut in the nvim config.

(defun me/slugify (string)
  "Convert STRING to a URL-friendly slug.
Lowercase, spaces to dashes, strip non-alphanumeric, collapse and trim dashes."
  (let ((s (downcase string)))
    (setq s (replace-regexp-in-string "[^a-z0-9 -]" "" s))
    (setq s (replace-regexp-in-string " " "-" s))
    (setq s (replace-regexp-in-string "-+" "-" s))
    (replace-regexp-in-string "^-\\|-$" "" s)))

(defun me/new-meeting-note (name)
  "Create a new meeting note named NAME under ~/notes/mt and visit it.
The note is saved as ~/notes/mt/<yymmdd>-<slug>.org, where SLUG is NAME
converted by `me/slugify'. If the file already exists it is visited
unchanged."
  (interactive "sMeeting name: ")
  (let* ((dir (expand-file-name "~/notes/mt"))
         (stamp (format-time-string "%y%m%d"))
         (slug (me/slugify name))
         (path (expand-file-name (concat stamp "-" slug ".org") dir)))
    (make-directory dir t)
    (unless (file-exists-p path)
      (with-temp-file path))
    (find-file path)))

;;; --- Quick notes ---------------------------------------------------------
;; SPC m m creates a new quick note under ~/notes/q as an org file,
;; timestamped to the second so every note gets a unique filename. Unlike
;; `me/new-meeting-note' there is no name prompt — just capture and go.

(defun me/new-quick-note ()
  "Create a new quick note under ~/notes/q and visit it.
The note is saved as ~/notes/q/<yymmdd>-<hhmmss>.org, created empty."
  (interactive)
  (let* ((dir (expand-file-name "~/notes/q"))
         (stamp (format-time-string "%y%m%d-%H%M%S"))
         (path (expand-file-name (concat stamp ".org") dir)))
    (make-directory dir t)
    (unless (file-exists-p path)
      (with-temp-file path))
    (find-file path)))

;;; --- Daily note ----------------------------------------------------------
;; SPC m d opens today's daily note under ~/notes as an org file, adapted
;; from the <leader>md shortcut in the nvim config. Re-opens the same file
;; if pressed again the same day. A new daily note is seeded from the
;; daily-note-template.org file that lives alongside this module; the
;; template's section headings and starter bullets remain, leaving the
;; content for the user to fill in. The {{date}} token in the template is
;; replaced with today's full date.

(defun me/daily-note ()
  "Open today's daily note under ~/notes and visit it.
The note is saved as ~/notes/dn_<yymmdd>.org. If the file does not yet
exist it is created from the daily-note template (the section headings
and one starter bullet per list, with no content filled in)."
  (interactive)
  (let* ((dir (expand-file-name "~/notes"))
         (stamp (format-time-string "%y%m%d"))
         (path (expand-file-name (concat "dn_" stamp ".org") dir))
         (template (expand-file-name "lisp/org/daily-note-template.org"
                                     user-emacs-directory)))
    (make-directory dir t)
    (unless (file-exists-p path)
      (with-temp-buffer
        (insert-file-contents template)
        (let ((date (format-time-string "%Y-%m-%d %A")))
          (goto-char (point-min))
          (while (search-forward "{{date}}" nil t)
            (replace-match date t t)))
        (write-file path)))
    (find-file path)))

(provide 'org-setup)
