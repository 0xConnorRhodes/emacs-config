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
  ;; `electric-indent-local-mode' is disabled per-buffer (in the lambda
  ;; below) so plain RET inserts a clean newline.  With it on (the global
  ;; default), `newline' is followed by `org-indent-line', which pads the
  ;; new line with leading spaces to match the surrounding element: a
  ;; continuation line under a list item, or any line under a manually-
  ;; indented paragraph, comes out shifted by several spaces.
  ;; `org-adapt-indentation' = nil does NOT prevent this -- it only governs
  ;; rule 3 (headline-relative indent); rules 1 & 2 (sibling / parent) still
  ;; fire.  The intentional bullet continuation (`org-return' on an item,
  ;; meow `D', `s-RET') calls `org-insert-item' directly and is unaffected.
  (org-mode . visual-line-mode)
  (org-mode . (lambda ()
                (setq line-spacing 0.15)
                (electric-indent-local-mode -1))))

;;; --- reveal.js presentations (org-re-reveal) ----------------------------
;; Export Org documents to reveal.js HTML slide decks.  From an org buffer,
;; `C-c C-e' then the `v v' sub-menu (set by `org-re-reveal-keys', default
;; ?v ?v ?b ?s) offers save-as-HTML / open-in-browser / subtree exports.
;; org-re-reveal is the maintained fork of org-reveal (GitLab: oer/org-re-reveal,
;; mirrored on MELPA).
;;
;; `org-re-reveal-root' defaults to "./reveal.js", which only renders when a
;; local reveal.js checkout sits beside the exported HTML.  Point it at the
;; jsDelivr CDN so exported decks are self-contained and play anywhere without
;; vendoring reveal.js.  Per-document overrides: `#+REVEAL_THEME:',
;; `#+REVEAL_TRANS:', `#+REVEAL_EXTRA_CSS:' etc.
(declare-function org-re-reveal-define-backend "org-re-reveal")
(declare-function org-export-get-backend       "ox")

(use-package org-re-reveal
  :after org
  :custom
  ;; jsDelivr serves reveal.js over the CDN so exported decks are
  ;; self-contained (no local reveal.js checkout beside the HTML).
  (org-re-reveal-root "https://cdn.jsdelivr.net/npm/reveal.js")
  ;; Auto-version-guessing only works for a LOCAL root (it reads
  ;; dist/reveal.js on disk).  With a remote URL you MUST pin the major
  ;; version, else export aborts with "Remote URL ... does not work with
  ;; version guessing".  "6" targets reveal.js 6.x (npm `latest`); the
  ;; jsDelivr URL above serves it.
  (org-re-reveal-revealjs-version "6")
  :config
  ;; The export backend + dispatch-menu keys are registered from
  ;; `org-re-reveal-keys'' `:set' setter (`org-re-reveal-define-menu'),
  ;; which only fires on a customize-set-value — NOT on a plain package
  ;; load.  Register explicitly so `C-c C-e v v …' is available without
  ;; the user first touching a custom variable.  Guarded so reloading
  ;; org-setup does not re-register a live backend.
  (unless (org-export-get-backend 're-reveal)
    (org-re-reveal-define-backend)))

(use-package htmlize
  ;; Optional companion: gives exported source blocks their syntax colours.
  ;; Without it org emits unstyled <pre> in the reveal deck.  Loads when
  ;; ox-html (the parent backend) loads.
  :after ox-html)

;;; --- Meeting notes -------------------------------------------------------
;; SPC m t creates a new meeting note under ~/notes/mt as an org file.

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
;; SPC m d opens today's daily note under ~/notes/dn as an org file. The notes
;; are created ahead of time by a nightly systemd timer (see
;; modules/jobs/zk-cron.nix -> create-daily-note, running
;; scripts/cron/create_daily_note.py),
;; NOT by Emacs: if a note is missing, Emacs raises an error instead of
;; silently creating a duplicate, which makes a notes-syncd sync gap obvious.
;; Each note also carries Yesterday / Tomorrow file links (rendered from the
;; template) for day-to-day navigation.

(defconst me/daily-note-dir (expand-file-name "~/notes/dn")
  "Directory holding daily notes named <yymmdd>.org.")

(defun me/daily-note--visit (stamp)
  "Visit the daily note for YYMMDD STAMP, or signal an error if missing.
The server creates notes ahead of time, so a missing note means sync
trouble — refuse to create it here."
  (let ((path (expand-file-name (concat stamp ".org") me/daily-note-dir)))
    (if (file-exists-p path)
        (find-file path)
      (user-error "Daily note missing: %s (check notes-syncd)" path))))

(defun me/daily-note ()
  "Open today's daily note, or error if it has not synced yet."
  (interactive)
  (me/daily-note--visit (format-time-string "%y%m%d")))

;;; --- bullet continuation ------------------------------------------------
;; Plain RET on a plain-list item continues the bullet; RET on an empty item
;; outdents it (or deletes the bullet at the top level) so a list can be
;; exited.  Meow's `D' (`meow-open-below') and `s-RET' insert a matching item
;; below without ever splitting the current line.  All three entry points
;; reuse `me/org--insert-matching-item-below', which moves to end of line and
;; calls `org-insert-item' with the checkbox flag when applicable, so every
;; bullet type (`-', `+', `*', numbered, and `- [ ]' checkboxes) is preserved.

(declare-function org-at-item-p    "org-list")
(declare-function org-outdent-item "org-list")
(declare-function org-insert-item  "org-list")
(declare-function org-meta-return  "org")
(declare-function meow-insert      "meow-command")
(defvar org-list-full-item-re)
(defvar org-mode-map)

(defun me/org--beginning-of-item-after-bullet ()
  "Return position immediately after the current item's bullet/checkbox.
Return nil when the current line is not a list item."
  (save-excursion
    (beginning-of-line 1)
    (when (looking-at org-list-full-item-re)
      (let ((box (match-end 3)))
        (if (not box) (match-end 1)
          (let ((after (char-after box)))
            (if (and after (= after ? )) (1+ box) box)))))))

(defun me/org--item-has-checkbox-p ()
  "Return non-nil if the list item on the current line has a checkbox."
  (save-excursion
    (beginning-of-line 1)
    (when (looking-at org-list-full-item-re)
      (match-end 3))))

(defun me/org--insert-matching-item-below ()
  "Insert a new item below matching the current bullet and checkbox.
Move to end of line first so the current item is never split.  Inserts
below the whole item by design (`org-insert-item' at end of line)."
  (end-of-line)
  (org-insert-item (me/org--item-has-checkbox-p)))

(defun me/org-insert-bullet-below ()
  "Insert a new org list item below, matching the bullet and checkbox.
Inserts below without splitting the current line.  When not on a list
item, defer to `org-meta-return' (e.g. to add a heading).  Bound to
`s-RET' in `org-mode-map'."
  (interactive)
  (if (save-excursion (org-at-item-p))
      (me/org--insert-matching-item-below)
    (org-meta-return)))

(defun me/org--return-continue-list (orig &rest args)
  "Continue org lists on plain RET instead of splitting the line.
`ORIG' is the original `org-return'; `ARGS' its arguments.  With a
prefix arg (`current-prefix-arg'), off a list item, or outside org
mode, fall back to default behaviour."
  (if (or current-prefix-arg
          (not (derived-mode-p 'org-mode))
          (not (save-excursion (org-at-item-p))))
      (apply orig args)
    (let ((after-bullet (me/org--beginning-of-item-after-bullet)))
      (if (and (eolp) after-bullet (= after-bullet (line-end-position)))
          ;; Empty item at end of line: exit the list.  Outdent one level,
          ;; or delete the bullet if already at the outermost level.
          (condition-case nil
              (org-outdent-item)
            (error (delete-region (line-beginning-position)
                                  (line-beginning-position 2))))
        ;; Otherwise insert a matching item below, without splitting.
        (me/org--insert-matching-item-below)))))

(defun me/org--meow-open-below-continue (orig)
  "Continue org lists when opening a line below with `meow-open-below'.
`ORIG' is the original `meow-open-below'.  On a list item, insert a
matching item below and enter insert state; otherwise behave normally."
  (if (or (not (derived-mode-p 'org-mode))
          (not (save-excursion (org-at-item-p))))
      (funcall orig)
    (me/org--insert-matching-item-below)
    (meow-insert)))

(with-eval-after-load 'org
  (require 'org-list)
  (define-key org-mode-map (kbd "s-<return>") #'me/org-insert-bullet-below)
  (advice-add 'org-return :around #'me/org--return-continue-list))

(with-eval-after-load 'meow-command
  (advice-add 'meow-open-below :around #'me/org--meow-open-below-continue))

(provide 'org-setup)
