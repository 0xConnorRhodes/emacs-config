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
;; Canonical notes vault. Single source of truth for every notes path in
;; Emacs — overridable via $NOTES_DIR (set by home.sessionVariables on nix,
;; by configs/zsh/zshrc on the laptop). Derive all subdirs from this so a
;; rename only touches the env var.
(defconst me/notes-dir (expand-file-name (or (getenv "NOTES_DIR") "~/n"))
  "Canonical notes vault directory.")

(defvar org-agenda-files)                  ; free-var silence for byte-compile

;;; --- agenda file discovery (recursive) ----------------------------------
;; `org-agenda-files' expands a directory element NON-recursively -- only
;; the vault's direct children are scanned -- so TODOs in mt/, dn/, q/,
;; work/, tasks/, zk/, saves/, t/ never reach the agenda.  Build a flat
;; recursive file list instead so every .org under the vault is tracked.
;;
;; The vault is small (~184 .org, <1 MB) and `directory-files-recursively'
;; walks it in ~1-2 ms, so the list is refreshed on every agenda command
;; rather than cached: capture, the daily-note timer, and the meeting/quick
;; note commands keep adding files, and a fresh walk picks them up with no
;; background timer and no restart.  Measured wall-clock cost of the wider
;; set is ~0.8 s of extra cold org-element parsing across all files (vs the
;; old 50-file top-level set) on the first agenda build after launch; the
;; warm element cache makes later builds far cheaper.

(defun me/collect-org-agenda-files ()
  "Return every .org file under `me/notes-dir', recursively.
The vault's top-level `s/' and `.git/' directories are skipped.
`s/' holds saved-article dumps with no actionable TODOs; skipping it
avoids ~0.5 s of cold org-element parsing on each agenda build."
  (let ((skip (list (expand-file-name "s" me/notes-dir)
                    (expand-file-name ".git" me/notes-dir))))
    (directory-files-recursively
     me/notes-dir "\\.org\\'"
     nil
     (lambda (dir) (not (member dir skip))))))

(defun me/refresh-org-agenda-files ()
  "Point `org-agenda-files' at every recursive .org under the notes vault.
Idempotent and cheap (~1-2 ms); called before each agenda command."
  (setq org-agenda-files (me/collect-org-agenda-files)))

(defun me/org-agenda-refresh (&rest _)
  "Refresh `org-agenda-files' before an agenda command builds its list.
Pass-through `:before' advice; ignores its arguments."
  (me/refresh-org-agenda-files))

(use-package org
  :ensure nil
  :custom
  (org-directory me/notes-dir)
  (org-default-notes-file (expand-file-name "inbox.org" org-directory))
  (org-startup-indented nil)
  (org-startup-folded 'showeverything)
  (org-pretty-entities t)
  (org-hide-leading-stars nil)
  (org-adapt-indentation nil)
  (org-blank-before-new-entry '((heading . nil) (plain-list-item . nil)))
  (org-catch-invisible-edits 'show-and-error)
  :config
  ;; Track TODOs in every .org under the vault (recursive) and keep the set
  ;; fresh as notes are added -- no restart, no background timer.
  (me/refresh-org-agenda-files)
  (dolist (cmd '(org-agenda org-agenda-list org-todo-list
                            org-tags-view org-search-view))
    (advice-add cmd :before #'me/org-agenda-refresh))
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
