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
(defconst me/notes-dir (expand-file-name (or (getenv "NOTES_DIR") "~/notes"))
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
  ;; Tags sit ONE space after the headline text (like the rest of the
  ;; vault's hand-typed headings). The default 77 right-aligns every tag
  ;; block to column 77, so any heading touched by a tag command (C-c C-q,
  ;; capture, agenda) gets padded with a wide run of spaces before `:tag:'.
  (org-tags-column 0)
  (org-blank-before-new-entry '((heading . nil) (plain-list-item . nil)))
  (org-catch-invisible-edits 'show-and-error)
  ;; TODO workflow with EXPLICIT fast-selection keys.  Org only shows the
  ;; single-key selection menu (e.g. `(t) TODO (d) DONE') when a keyword
  ;; carries a letter in parens -- without one, `org-todo' silently CYCLES
  ;; to the next state no matter what `org-use-fast-todo-selection' is
  ;; (its default `auto' means "use the menu whenever fast-keys exist",
  ;; and a plain `t' is coerced back to `auto' by the option's :set).
  ;; WAIT / STRT / HOLD sit BEFORE the `|' so they are "not done" states
  ;; (the agenda counts only post-`|' keywords as completed).  HOLD is the
  ;; parked state: neither actionable (TODO) nor finished (DONE).  STRT
  ;; ("started") shares HOLD's violet and its not-done status.
  ;; These keys are what make `SPC m t t' = TODO, `SPC m t d' = DONE; add
  ;; more `"WORD(k)"' entries (e.g. `"NEXT(n)"') to grow the menu.
  (org-todo-keywords
   '((sequence "TODO(t)" "WAIT(w)" "STRT(s)" "HOLD(h)" "|" "DONE(d)")))
  ;; Per-keyword colours (tokyonight-moon palette): WAIT amber, STRT and
  ;; HOLD violet.
  (org-todo-keyword-faces
   '(("WAIT" . "#e0af68")
     ("STRT" . "#bb9af7")
     ("HOLD" . "#bb9af7")))
  (org-use-fast-todo-selection 'auto)    ; default; set for clarity/robustness
  ;; Don't persist org's element cache to disk.  The saved cache goes stale
  ;; when files change outside Emacs (syncthing), and restoring it on a cold
  ;; start trips one-shot "Org parser error ... Resetting" warnings on the
  ;; first agenda run.  Cost: the first parse of each file is a bit slower.
  (org-element-cache-persistent nil)
  ;; Silence org-element--cache warning popups ("Got empty parent while
  ;; parsing", "Invalid LIMIT boundary", "Added org-data parent to
  ;; non-headline"). They fire when notes-syncd rewrites a file and
  ;; auto-revert swaps the buffer mid-parse; org detects the stale cache,
  ;; resets it, reparses. Self-healing, no data lost -- the popup is pure
  ;; noise. Cache resets still happen and warnings still land quietly in
  ;; *Warnings*; only the popup is suppressed. Want zero trace, swap in
  ;; `warning-suppress-log-types'.
  ;; See learnings/org-element-cache-wrong-side-of-point.md.
  (warning-suppress-types '((org-element)))
  :config
  ;; Track TODOs in every .org under the vault (recursive) and keep the set
  ;; fresh as notes are added -- no restart, no background timer.
  (me/refresh-org-agenda-files)
  (dolist (cmd '(org-agenda org-agenda-list org-todo-list
                            org-tags-view org-search-view))
    (advice-add cmd :before #'me/org-agenda-refresh))
  ;; Structure-template picker (`C-c C-,'): `p' and `l' get drawer entries
  ;; and stock `l' (export latex) moves to `L'.  The stock command would
  ;; render these as `#+begin_foo' special blocks, which org does NOT treat
  ;; as drawers -- the advice below turns `p'/`l' into real `:PROPERTIES:'
  ;; / `:LOGBOOK:' drawers instead (see
  ;; `me/org-insert-structure-template--drawers').  The picker passes the
  ;; alist VALUE back as the template type, so `l' and `L' must not share
  ;; the stock value: the stock `l' entry is deleted, not shadowed.
  (setq org-structure-template-alist
        (delete '("l" . "export latex") org-structure-template-alist))
  (add-to-list 'org-structure-template-alist '("L" . "export latex"))
  (add-to-list 'org-structure-template-alist '("l" . "logbook"))
  (add-to-list 'org-structure-template-alist '("p" . "properties"))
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

;;; --- agenda pre-warm ------------------------------------------------------
;; The first agenda view on a cold start visits every agenda file (609 as
;; of 2026-09), taking 10s+.  ~90% of that is per-buffer org-mode
;; activation, not the agenda scan.  Do it at startup, in the background:
;; a time-budgeted timer (~25ms of work per 40ms tick) visits each file
;; with `find-file-noselect' and KEEPS the buffer alive — the warmth lives
;; in open buffers (visits are what's expensive; re-parsing is not), and
;; these are the same buffers the first agenda run would leave behind
;; anyway.  Chunks are small enough that Emacs stays fully interactive, so
;; nothing else (dashboard included) needs to wait on it.  Progress is
;; logged to *Messages* only (no echo-area display — it's distracting;
;; switch to the *Messages* buffer to watch it); the pass stops early if
;; the user opens the agenda first, since that visit does the same
;; warming synchronously.

(defvar me/agenda-prewarm-queue nil
  "Agenda files not yet visited by the current warming pass.")
(defvar me/agenda-prewarm-total 0
  "File count when the current warming pass started.")
(defvar me/agenda-prewarm-started nil
  "Non-nil once a warming pass has run (once per Emacs session).")

(defun me/agenda-prewarm-log (fmt &rest args)
  "Log warming progress to *Messages* without displaying it in the echo area."
  (let ((inhibit-message t))
    (apply #'message fmt args)))

(defun me/agenda-prewarm-step ()
  "Visit agenda files for ~25ms, print progress, and reschedule self.
Stops when the queue empties or the user opened the agenda themselves
(an open agenda means their visit is doing the same work)."
  (cond
   ((get-buffer "*Org Agenda*")
    (me/agenda-prewarm-log "Agenda prewarm: agenda already open, stopping"))
   ((null me/agenda-prewarm-queue)
    (me/agenda-prewarm-log "Agenda prewarm: done (%d files)"
                               me/agenda-prewarm-total))
   (t
    (let ((deadline (+ (float-time) 0.025)))
      (while (and me/agenda-prewarm-queue (< (float-time) deadline))
        (let ((file (pop me/agenda-prewarm-queue)))
          (condition-case err
              (find-file-noselect file)
            (error (me/agenda-prewarm-log
                    "Agenda prewarm: skipped %s: %s" file err)))))
      (me/agenda-prewarm-log "Agenda prewarm: %d/%d files"
                                 (- me/agenda-prewarm-total
                                    (length me/agenda-prewarm-queue))
                                 me/agenda-prewarm-total)
      (run-with-timer 0.04 nil #'me/agenda-prewarm-step)))))

(defun me/agenda-prewarm ()
  "Queue every agenda file for background warming, once per session."
  (unless me/agenda-prewarm-started
    (setq me/agenda-prewarm-started t
          me/agenda-prewarm-queue (me/collect-org-agenda-files)
          me/agenda-prewarm-total (length me/agenda-prewarm-queue))
    (when me/agenda-prewarm-queue
      (me/agenda-prewarm-log "Agenda prewarm: 0/%d files"
                                 me/agenda-prewarm-total)
      (run-with-timer 0.1 nil #'me/agenda-prewarm-step))))

;; `emacs-startup-hook' fires after init in both a normal start and a
;; `--daemon' boot (warming the daemon before the first client frame).
(add-hook 'emacs-startup-hook #'me/agenda-prewarm)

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
(declare-function browse-url-file-url          "browse-url" (file))

;; org-re-reveal calls browse-url-file-url without requiring
;; browse-url first, so on a fresh install its native compilation
;; warns that the function is not known to be defined.  Load
;; browse-url before org-re-reveal so the function is defined.
(require 'browse-url)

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

;;; --- TODO state (SPC m t) ------------------------------------------------
;; SPC m t changes the TODO state of the headline at point via Org's
;; built-in single-key fast-selection menu.  IMPORTANT: the menu only
;; appears because `org-todo-keywords' above defines fast-keys
;; (`TODO(t)', `DONE(d)').  Without those parenthesised letters Org
;; silently CYCLES states instead of showing the menu -- which is the
;; "mtt just cycles" symptom.  With them:
;;
;;   SPC m t t  -> mark TODO
;;   SPC m t w  -> mark WAIT
;;   SPC m t s  -> mark STRT
;;   SPC m t h  -> mark HOLD
;;   SPC m t d  -> mark DONE
;;   (and one key per extra `"WORD(k)"' keyword)
;;
;; The meow leader key is global (not org-specific), so wrap `org-todo'
;; to dispatch by mode and error cleanly in other buffers instead of
;; backtracing.

(declare-function org-todo        "org")
(declare-function org-agenda-todo "org-agenda")
(declare-function org-read-date  "org")

(defun me/org-todo ()
  "Change the TODO state of the headline at point via Org's single-key menu.
In an org buffer runs `org-todo'; in an org-agenda buffer runs
`org-agenda-todo'.  Both -- thanks to the fast-keys in
`org-todo-keywords' -- pop the `(t) TODO (d) DONE' selection menu and
read one key: `SPC m t t' marks TODO, `SPC m t w' marks WAIT,
`SPC m t s' marks STRT, `SPC m t h' marks HOLD, `SPC m t d' marks DONE.
`org-agenda-todo' jumps to the agenda line's underlying headline and
runs `org-todo' there interactively, so the SAME menu shows in agenda
views and the change propagates to the org file.  Errors cleanly
outside org/org-agenda so the global `SPC m t' leader key degrades
gracefully."
  (interactive)
  (cond
   ((derived-mode-p 'org-agenda-mode)
    (call-interactively #'org-agenda-todo))
   ((derived-mode-p 'org-mode)
    (call-interactively #'org-todo))
   (t
    (user-error "org-todo only works in org-mode buffers"))))

;;; --- Meeting notes -------------------------------------------------------
;; SPC m c creates a new meeting note under $NOTES_DIR/mt as an org file.
;; SPC m C does the same but first opens Org's date picker so the meeting
;; can be created days in advance; <yymmdd> in the filename is the picked
;; date, so the file is already named for the day of the meeting.
;;
;; A newly created note is stamped (see `me/meeting-note--stamp') with
;; the creation instant only: the meeting name and date are already in
;; the filename, so they are not repeated in the content.  The stamp
;; is written into the file content, so it survives the
;; notes sync into CouchDB and any later edit, unlike a file mtime or
;; the sync database's updated_at (which is last edit, not creation).
;; That is what lets a later reader (e.g. an SE note job) pin the
;; note's creation time decisively.  Existing files are visited
;; unchanged, so a stamp is always the original creation stamp, never
;; a rewrite.  A new note opens with point on the line after the
;; stamp's blank line, in insert state, ready for a heading or notes.

(defun me/slugify (string)
  "Convert STRING to a URL-friendly slug.
Lowercase, spaces to dashes, strip non-alphanumeric, collapse and trim dashes."
  (let ((s (downcase string)))
    (setq s (replace-regexp-in-string "[^a-z0-9 -]" "" s))
    (setq s (replace-regexp-in-string " " "-" s))
    (setq s (replace-regexp-in-string "-+" "-" s))
    (replace-regexp-in-string "^-\\|-$" "" s)))

(defun me/meeting-note--stamp (created)
  "Return the creation stamp for a new meeting note.
CREATED is the creation instant (an internal time value).  The stamp
is the single in-buffer setting #+created_at: (ISO 8601 with
timezone, from CREATED), followed by a blank line, so the first
content line is the one after the blank line.  The meeting name and
date are not stamped; they are already in the file name (see
`me/new-meeting-note--create')."
  (concat "#+created_at: "
          (format-time-string "%Y-%m-%dT%H:%M:%S%:z" created) "\n"
          "\n"))

(declare-function meow-insert "meow-command")

(defun me/new-meeting-note--create (name time)
  "Create a meeting note named NAME dated TIME under $NOTES_DIR/mt and visit it.
The note is saved as $NOTES_DIR/mt/<yymmdd>-<slug>.org, where YYMMDD is
derived from TIME (an internal time value) and SLUG is NAME converted by
`me/slugify'. A new file is created holding only its creation stamp
(see `me/meeting-note--stamp') and is visited with point on the line
after the stamp's blank line, in insert state. If the file already
exists it is visited unchanged."
  (let* ((dir (expand-file-name "mt" me/notes-dir))
         (stamp (format-time-string "%y%m%d" time))
         (slug (me/slugify name))
         (path (expand-file-name (concat stamp "-" slug ".org") dir))
         (new-file (not (file-exists-p path))))
    (make-directory dir t)
    (when new-file
      (with-temp-file path
        (insert (me/meeting-note--stamp (current-time)))))
    (find-file path)
    (when new-file
      (goto-char (point-max))
      (meow-insert))))

(defun me/new-meeting-note (name)
  "Create a new meeting note named NAME under $NOTES_DIR/mt and visit it.
The note is saved as $NOTES_DIR/mt/<yymmdd>-<slug>.org, where SLUG is NAME
converted by `me/slugify'. If the file already exists it is visited
unchanged."
  (interactive "sMeeting name: ")
  (me/new-meeting-note--create name (current-time)))

(defun me/new-meeting-note-on (name time)
  "Like `me/new-meeting-note', but prompt for the meeting date first.
Uses Org's date picker (`org-read-date'), so the file can be created in
advance; RET picks today. TIME is the picked date as an internal time
value."
  (interactive
   (let ((time (org-read-date nil t nil "Meeting date: ")))
     (list (read-string "Meeting name: ") time)))
  (me/new-meeting-note--create name time))

;;; --- Quick notes ---------------------------------------------------------
;; SPC m y creates a new quick note under $NOTES_DIR/q as an org file,
;; timestamped to the second so every note gets a unique filename. Unlike
;; `me/new-meeting-note' there is no name prompt — just capture and go.

(defun me/new-quick-note ()
  "Create a new quick note under $NOTES_DIR/q and visit it.
The note is saved as $NOTES_DIR/q/<yymmdd>-<hhmmss>.org, created empty."
  (interactive)
  (let* ((dir (expand-file-name "q" me/notes-dir))
         (stamp (format-time-string "%y%m%d-%H%M%S"))
         (path (expand-file-name (concat stamp ".org") dir)))
    (make-directory dir t)
    (unless (file-exists-p path)
      (with-temp-file path))
    (find-file path)))

;;; --- Tasks ---------------------------------------------------------------
;; SPC m e creates a new task note under $NOTES_DIR/tasks. Same timestamped
;; filename scheme as quick notes; the buffer is seeded with a level-1 TODO
;; headline and point after `* TODO ' ready to type the title (mirrors the
;; Android "New Task" launcher shortcut).

(declare-function meow-insert "meow-command")

(defun me/new-task ()
  "Create a new task note under $NOTES_DIR/tasks and visit it.
The note is saved as $NOTES_DIR/tasks/<yymmdd>-<hhmmss>.org, seeded with a
TODO headline. Point starts after `* TODO '."
  (interactive)
  (let* ((dir (expand-file-name "tasks" me/notes-dir))
         (stamp (format-time-string "%y%m%d-%H%M%S"))
         (path (expand-file-name (concat stamp ".org") dir)))
    (make-directory dir t)
    (unless (file-exists-p path)
      (with-temp-file path
        (insert "* TODO ")))
    (find-file path)
    (goto-char (point-max))
    (meow-insert)))

;;; --- Daily note ----------------------------------------------------------
;; SPC m d opens today's daily note under $NOTES_DIR/dn as an org file. The notes
;; are created ahead of time by a nightly systemd timer on the notes
;; host (a cron-style scheduled job: create-daily-note, running a
;; create_daily_note.py script),
;; NOT by Emacs: if a note is missing, Emacs raises an error instead of
;; silently creating a duplicate, which makes a notes-syncd sync gap obvious.
;; Each note also carries Yesterday / Tomorrow file links (rendered from the
;; template) for day-to-day navigation.

(defconst me/daily-note-dir (expand-file-name "dn" me/notes-dir)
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
;; Plain RET on a plain-list item: mid-line in the item's text it SPLITS
;; the item at point (the tail moves onto a new matching item below,
;; Workflowy-style; checkbox and numbering carried, point lands right
;; before the tail); at EOL it continues the list with an empty matching
;; item below; on an empty item it outdents (or strips the bullet at the
;; top level, leaving a blank line) so a list can be exited.  Meow's `D'
;; (`meow-open-below') inserts a matching item below without splitting the
;; current line.
;;
;; The two dedicated key chords each force ONE bullet kind, ignoring the
;; surrounding list entirely:
;;
;;   `s-RET' / `s-S-RET'  (Cmd-Enter / Cmd-Shift-Enter)  ALWAYS insert a `*'
;;      headline below / above -- never a plain-list bullet, even when the
;;      cursor is on a `- ' item.  The level matches the enclosing heading
;;      (top-level text or a top-level list gets a level-1 `*').
;;
;;   `M-RET' / `M-S-RET'  (Opt-Return / Opt-Shift-Return)  insert a dash
;;      item below / above that MATCHES the current line's checkbox state:
;;      `- [ ] ' when the current line is a checkbox item (`- [ ]'/`- [x]',
;;      always freshly unchecked), plain `- ' otherwise -- never a headline,
;;      never `+', never numbered.  Indentation is copied from the current
;;      line so nested lists stay nested.
;;
;;   `S-RET' (Shift-Return) inserts a CONTINUATION line of the current
;;      item -- a new line indented to align with the item's body (the column
;;      right after `- ' / `- [ ] ' / the numbered bullet) but with NO new
;;      bullet, so more content can be appended to the SAME item instead of
;;      starting a new one.  Plain RET starts a fresh item; `S-RET' extends
;;      the current one.  Off a list item it falls back to a normal return.
;;
;; The dedicated chords each move point past the current line before
;; inserting, so the current line is never split; plain RET mid-line is
;; the one deliberate split.  Each chord ends in `(meow-insert)' so the new
;; bullet can be named immediately, with point left right after the prefix.

(declare-function org-at-item-p      "org-list")
(declare-function org-outdent-item   "org-list")
(declare-function org-outdent-item-tree "org-list")
(declare-function org-shifttab       "org")
(declare-function org-timestamp          "org")
(declare-function org-timestamp-inactive  "org")
(declare-function org-insert-item    "org-list")
(declare-function org-current-level  "org")
(declare-function org-at-heading-p   "org")
(declare-function org-end-of-subtree "org")
(declare-function org-return         "org")
(declare-function org-promote-subtree "org")
(declare-function org-open-at-point "ol")
;; `meow-insert' declared above for `me/new-task'.
(defvar org-list-full-item-re)
(defvar org-mode-map)
(defvar org-link-frame-setup)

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

(defun me/org--bullet-start ()
  "Return the buffer position of the current list item's bullet.
Assumes the current line is a list item.  This is the first
non-whitespace column (the bullet character itself); point at or
before it counts as being to the LEFT of the bullet."
  (save-excursion
    (beginning-of-line)
    (skip-syntax-forward " ")
    (point)))

(defun me/org--item-has-checkbox-p ()
  "Return non-nil if the list item on the current line has a checkbox."
  (save-excursion
    (beginning-of-line 1)
    (when (looking-at org-list-full-item-re)
      (match-end 3))))

(defun me/org--dash-bullet ()
  "Return the dash bullet prefix matching the current line's checkbox state.
`- [ ] ' when the current line is a checkbox item (`- [ ]'/`- [x]',
always freshly unchecked), plain `- ' otherwise (plain dash item,
non-list line, or blank line).  Used by the Opt-Return chords so they
continue the bullet kind already in use, rather than always forcing a
bare `- '."
  (if (me/org--item-has-checkbox-p)
      "- [ ] "
    "- "))

(defun me/org-uncheck-all-checkboxes ()
  "Reset every checkbox in the current buffer to unchecked (`- [ ]').
Turns `[X]' and `[-]' (partial) checkboxes back into `[ ]', then
refreshes any statistics cookies like [2/5] or [40%].  Useful for
reusable checklists such as a packing list."
  (interactive)
  (unless (derived-mode-p 'org-mode)
    (user-error "Not in an org-mode buffer"))
  (let ((count 0))
    (save-excursion
      (goto-char (point-min))
      (while (re-search-forward
              "^[ \t]*\\(?:[-+*]\\|[0-9]+[.)]\\) +\\(\\[[X-]\\]\\)" nil t)
        (replace-match "[ ]" t t nil 1)
        (setq count (1+ count)))
      (org-update-statistics-cookies t))
    (message "Unchecked %d checkbox%s" count (if (= count 1) "" "es"))))

(defun me/org--insert-matching-item-below ()
  "Insert a new item below matching the current bullet and checkbox.
Move to end of line first so the current item is never split.  Inserts
below the whole item by design (`org-insert-item' at end of line)."
  (end-of-line)
  (org-insert-item (me/org--item-has-checkbox-p)))

(defun me/org--blank-line-p ()
  "Return non-nil if the current line is empty or whitespace-only."
  (save-excursion
    (beginning-of-line)
    (looking-at-p "[ \t]*$")))

(defun me/org--current-line-indentation ()
  "Return the leading whitespace of the current line as a string."
  (save-excursion
    (beginning-of-line)
    (buffer-substring-no-properties
     (point) (progn (skip-syntax-forward " ") (point)))))

(defun me/org--headline-prefix ()
  "Return the `*'-and-space prefix for a new headline at point.
Level 1 at the top of the file (or anywhere outside a headline); under
a level-N heading the new headline is also level N.  `org-insert-heading'
is NOT used: at BOL of a list item / body line it CONVERTS that line to
a heading instead of inserting one above, so the prefix is built by
hand from `org-current-level'."
  (concat (make-string (or (org-current-level) 1) ?*) " "))

;; Fold-awareness helpers below (org 9.6+; org-fold is loaded as part
;; of org itself, so the "org" file string resolves at compile time).
(declare-function org-fold-region "org")
(declare-function org-fold-folded-p "org")
(declare-function org-update-statistics-cookies "org")
(defvar org-fold-core-style)

(defun me/org--reveal-inserted-line ()
  "Keep the line at point visible when it was inserted beside a fold.
Mirrors the visibility fixup stock `org-insert-heading' performs after
inserting a heading.  Needed because inserting a sibling past a FOLDED
subtree that runs to the end of the buffer makes the new text land
against (or inside) the fold: with the `text-properties' fold style
`org-fold-core--fix-folded-region' re-folds the inserted stars and the
newline before them, and with `overlays' the insertion can land inside
the fold overlay.  The new heading then renders as a bare `...' and the
first key typed at it trips `org-catch-invisible-edits' (\='Edit in
invisible region aborted, repeat to confirm with text visible\='),
eating the keypress.  Reveal the previous line's newline plus the
inserted line (text properties), or pull the fold overlay's end back
before the new line (overlays) -- the folded subtree above stays
folded either way."
  (if (eq org-fold-core-style 'text-properties)
      ;; Reveal from the previous line's end through the inserted
      ;; line AND its trailing newline: point sits at EOL of the new
      ;; line, so the char AT point (the line's newline, possibly still
      ;; part of the old fold run) must be visible too.
      (org-fold-region (max (point-min) (line-end-position 0))
                       (min (point-max) (1+ (line-end-position)))
                       nil 'headline)
    ;; Overlay style: the fold overlay may swallow the inserted line
    ;; (or, after org's own fragile-fold fixup, leave the line's
    ;; trailing newline hidden in a stray overlay).  Folds starting
    ;; before the new line get their end pulled back (what stock
    ;; `org-insert-heading' does); folds lying entirely inside the
    ;; new line + its newline are deleted -- there is nothing left to
    ;; fold there.  A fold overlay is recognised by its `invisible'
    ;; value: the headline folding spec is `outline' in org 9.7
    ;; (Emacs 30) and was renamed `org-fold-outline' in org 9.8
    ;; (Emacs 31); accept both.
    (let ((from (max (point-min) (line-end-position 0)))
          (to (min (point-max) (1+ (line-end-position)))))
      (dolist (o (overlays-in from to))
        (when (memq (overlay-get o 'invisible) '(outline org-fold-outline))
          (if (< (overlay-start o) from)
              ;; Fold starts before the new line: pull its end back,
              ;; keeping the folded subtree above folded (stock
              ;; `org-insert-heading' behaviour).
              (move-overlay o (overlay-start o) from)
            ;; Fold starts inside the new line + its newline: either
            ;; it only covers that (delete -- nothing left to fold,
            ;; e.g. the buffer's final newline) or it continues below
            ;; (push its start past the new line, e.g. a dash inserted
            ;; directly above a folded subtree).
            (if (<= (overlay-end o) to)
                (delete-overlay o)
              (move-overlay o to (overlay-end o)))))))))

(defun me/org-insert-headline-below ()
  "Insert a `*' headline below the current line, never splitting it.
Bound to `s-RET' (Cmd-Enter).  The level matches the enclosing heading
(top-level text or a top-level list gets a level-1 `*').  A headline is
inserted even when the cursor is on a `- ' list item.  On a blank line
the headline is placed ON that line (its whitespace cleared, since a
headline's `*' must sit at column 0).

When point is on a headline, the new sibling headline is inserted AFTER
the whole subtree (body text + child headings), not directly below the
title line -- mirroring `org-insert-heading-respect-content'.  This
matters most when the heading is FOLDED: its body is invisible, so a
plain end-of-line insert would silently land between the title and its
body, splitting the subtree.  `org-end-of-subtree' is called with
INVISIBLE-OK = t so folded text is traversed to the real subtree end."
  (interactive)
  (let ((prefix (me/org--headline-prefix)))
    (cond
     ;; On a heading: jump past the whole subtree (body + child headings)
     ;; so the new sibling lands BELOW the current heading's body, not
     ;; between the title and its body.  invisible-ok = t traverses a
     ;; folded subtree's invisible text to the true end.
     ((org-at-heading-p)
      (org-end-of-subtree t)            ; point -> end of last content line
      (insert "\n"))
     ((me/org--blank-line-p)
      (delete-region (line-beginning-position) (line-end-position)))
     (t
      (end-of-line)
      (insert "\n")))
    (insert prefix)
    ;; Inserting past a folded subtree can re-hide the new line (see
    ;; `me/org--reveal-inserted-line'); keep it visible.
    (me/org--reveal-inserted-line))
  (meow-insert))

(defun me/org-insert-headline-above ()
  "Insert a `*' headline above the current line, never splitting it.
Bound to `s-S-RET' (Cmd-Shift-Enter), the above-mirror of
`me/org-insert-headline-below'.  The level matches the enclosing
heading.  On a blank line the headline is placed ON that line."
  (interactive)
  (let ((prefix (me/org--headline-prefix)))
    (cond
     ((me/org--blank-line-p)
      (delete-region (line-beginning-position) (line-end-position))
      (insert prefix))
     (t
      (beginning-of-line)
      (insert prefix "\n")
      (forward-line -1)
      (end-of-line))))
  (meow-insert))

(defun me/org-insert-dash-below ()
  "Insert a dash item below the current line, never splitting it.
Bound to `M-RET' (Opt-Return).  The bullet MATCHES the current line's
checkbox state (see `me/org--dash-bullet'): `- [ ] ' when the current
line is a checkbox item (always freshly unchecked), plain `- '
otherwise.  Never a headline, never `+', never numbered.  Indentation
is copied from the current line so nested lists stay nested; on a
blank line the dash is placed ON that line (preserving its
indentation)."
  (interactive)
  (let ((prefix (concat (me/org--current-line-indentation)
                        (me/org--dash-bullet))))
    (if (me/org--blank-line-p)
        (delete-region (line-beginning-position) (line-end-position))
      (end-of-line)
      (insert "\n"))
    (insert prefix)
    ;; Same fold hazard as `me/org-insert-headline-below': a dash
    ;; inserted at a fold boundary can be re-hidden.
    (me/org--reveal-inserted-line))
  (meow-insert))

(defun me/org-insert-dash-above ()
  "Insert a dash item above the current line, never splitting it.
Bound to `M-S-RET' (Opt-Shift-Return), the above-mirror of
`me/org-insert-dash-below'.  The bullet MATCHES the current line's
checkbox state (see `me/org--dash-bullet'): `- [ ] ' when the current
line is a checkbox item, plain `- ' otherwise.  On a blank line the
dash is placed ON that line."
  (interactive)
  (let ((prefix (concat (me/org--current-line-indentation)
                        (me/org--dash-bullet))))
    (if (me/org--blank-line-p)
        (delete-region (line-beginning-position) (line-end-position))
      (beginning-of-line)
      (insert prefix "\n")
      (forward-line -1)
      (end-of-line)))
  (meow-insert))

(defun me/org-insert-continuation-below ()
  "Insert a body-continuation line for the current list item, no new bullet.
Bound to `S-<return>' (Shift-Return).  On a list item, move to end of line
and insert a new line indented to align with the item's body -- the column
right after the bullet and checkbox (`- ' / `- [ ] ' / a numbered bullet) --
so the new line belongs to the SAME item rather than continuing the list
with a fresh bullet.  This is the `add more content to THIS item' return:
plain RET starts a new item, `S-RET' instead appends to the current one.
The current line is never split.  Off a list item it behaves like a normal
return (delegating to `org-return')."
  (interactive)
  (if (not (save-excursion (org-at-item-p)))
      (org-return)
    (let ((after-bullet (me/org--beginning-of-item-after-bullet)))
      (end-of-line)
      (insert "\n")
      (insert (make-string (save-excursion (goto-char after-bullet)
                                           (current-column))
                           ? )))
    (meow-insert)))

(defun me/org--return-continue-list (orig &rest args)
  "Split or continue org lists on plain RET.
`ORIG' is the original `org-return'; `ARGS' its arguments.  With a
prefix arg (`current-prefix-arg'), off a list item, outside org mode,
or with point at/before the bullet (i.e. to the LEFT of the bullet),
fall back to default `org-return' behaviour -- the item line is split
at point and pushed down, no new bullet is added.  Otherwise
`org-insert-item' runs AT point, which covers every case by position:
mid-line in the item's text the item is SPLIT there (the tail becomes
a new matching item below -- bullet kind, checkbox, and numbering
preserved, point left right before the tail, like markdown RET);
at EOL a fresh empty matching item opens below; point in the bullet
region itself lands textually the same (an empty item above the tail);
an empty item at EOL exits the list (outdent one level, or a blank
line at the top level)."
  (if (or current-prefix-arg
          (not (derived-mode-p 'org-mode))
          (not (save-excursion (org-at-item-p))))
      (apply orig args)
    (let ((after-bullet (me/org--beginning-of-item-after-bullet))
          (bullet-start (me/org--bullet-start)))
      (cond
       ;; Point at/before the bullet: a plain RET should just split the
       ;; line there (pushing the item down) -- NOT continue the list.
       ((<= (point) bullet-start)
        (apply orig args))
       ;; Empty item at end of line: exit the list.  Outdent one level,
       ;; or strip the bullet (leaving a blank line) if already at the
       ;; outermost level.  Delete only the item text, not the newline
       ;; -- otherwise the following line is pulled up and any content
       ;; below the list disappears from its own line.
       ((and (eolp) after-bullet (= after-bullet (line-end-position)))
        (condition-case nil
            (org-outdent-item)
          (error (delete-region (line-beginning-position)
                                (line-end-position)))))
       ;; Otherwise `org-insert-item' AT point: mid-line it splits the
       ;; item there (the tail moves onto a new matching item below,
       ;; like markdown RET); at EOL it opens an empty matching item
       ;; below.  Deliberately NOT `me/org--insert-matching-item-below'
       ;; (that one forces EOL first, killing the mid-line split).
       (t (org-insert-item (me/org--item-has-checkbox-p)))))))

(defun me/org--meow-open-below-continue (orig)
  "Continue org lists when opening a line below with `meow-open-below'.
`ORIG' is the original `meow-open-below'.  On a list item, insert a
matching item below and enter insert state; otherwise behave normally."
  (if (or (not (derived-mode-p 'org-mode))
          (not (save-excursion (org-at-item-p))))
      (funcall orig)
    (me/org--insert-matching-item-below)
    (meow-insert)))

;;; --- tab / shift-tab: state-aware indent and fold cycling -------------
;; TAB / S-TAB behaviour depends on the meow state (meow state keymaps do
;; not bind TAB or <backtab>, so these org-mode-map bindings are reached in
;; BOTH normal and insert state):
;;
;;   INSERT state, cursor on a heading:
;;     TAB    -> demote the whole subtree one level (one more `*')
;;     S-TAB  -> promote the whole subtree one level (one fewer `*')
;;   Subheadings travel with the parent (`org-demote-subtree' /
;;   `org-promote-subtree' rewrite the entire subtree).
;;
;;   INSERT state, cursor on a plain-list item:
;;     S-TAB  -> outdent the item tree one level (org-list uses 2 columns
;;               per level); TAB stays `org-cycle'.
;;
;;   NORMAL state, cursor ON a heading:
;;     TAB    -> stock `org-cycle' (folded -> children -> subtree)
;;     S-TAB  -> cycle THAT heading's subtree too (first press folds it)
;;   NORMAL state, cursor elsewhere:
;;     S-TAB  -> stock `org-shifttab' global visibility cycling
;;              (overview -> contents -> show all)
;;   i.e. fold toggling in both states; on a heading S-TAB folds the
;;   heading at point rather than collapsing the whole buffer.
;;   Whole-file folding is NOT on a tab chord -- Ctrl+Shift+Tab proved
;;   untrustworthy across GUI event spellings (see
;;   learnings/org-bullet-continuation.md) -- it lives on `SPC m f'
;;   (`me/org-fold-all', bound in keybinds.el).

(declare-function org-cycle         "org")
(declare-function org-list-struct   "org-list")
(declare-function org-list-has-child-p "org-list")
(declare-function org-list-get-item-end-before-blank "org-list")
(declare-function outline-next-heading "outline")
(defvar org-cycle-subtree-status)
(declare-function org-demote-subtree "org")
(declare-function org-fold-hide-sublevels "org-fold")
(declare-function org-fold-show-all "org-fold")
(declare-function meow-insert-mode-p "meow-util")

(defun me/org--insert-state-p ()
  "Return non-nil when meow is active in insert state in this buffer.
Nil when meow is not loaded/enabled, so non-meow sessions keep stock
TAB/S-TAB behaviour."
  (and (fboundp 'meow-insert-mode-p)
       (meow-insert-mode-p)))

(defun me/org--visibility-signature (beg end)
  "Return the list of invisible positions in BEG..END.
This is how a fold state is observed in batch Emacs (no redisplay):
a position is folded when its `invisible' char property (set by
org-fold via text properties or overlays, both read by
`get-char-property') is non-nil.  Two cycle states that produce the
same signature render identically."
  (let ((pos beg) sig)
    (while (< pos end)
      (when (get-char-property pos 'invisible) (push pos sig))
      (setq pos (1+ pos)))
    (nreverse sig)))

(defun me/org--cycle-target ()
  "Return (BEG END HAS-CHILDREN) for the heading or item at point.
BEG..END spans the heading subtree or the list item (up to its end
before any trailing blank line).  HAS-CHILDREN is non-nil when the
heading has a subheading or the item has a child item.  Return nil
when point is on neither (a body line, a table, ...), where
`org-cycle' does something other than local fold cycling."
  (save-excursion
    (cond
     ((org-at-heading-p)
      (let ((beg (line-beginning-position))
            (level (funcall outline-level)))
        (list beg
              (save-excursion (org-end-of-subtree t t) (point))
              (save-excursion
                (outline-next-heading)
                (and (org-at-heading-p)
                     (> (funcall outline-level) level))))))
     ((org-at-item-p)
      (let* ((beg (line-beginning-position))
             (struct (org-list-struct)))
        (list beg
              (org-list-get-item-end-before-blank beg struct)
              (org-list-has-child-p beg struct))))
     (t nil))))

(defun me/org--cycle-skip-redundant ()
  "Run `org-cycle', skipping a local state that changes nothing.
Stock local cycling is folded -> children -> subtree -> folded.
When an item's or heading's children are flat (children exist, but
nothing below them: no grandchildren, no child body or continuation),
the children and subtree views are identical, so the press that
moves children -> subtree visibly does nothing and it takes three
presses to get back to folded.  Detect that case directly: point is
on a heading/item WITH children, the cycle changed
`org-cycle-subtree-status' (a local fold transition happened), yet
the invisibility signature of the subtree did not change.  Then
cycle once more within the same press, landing on the next distinct
state (folded); the second cycle's echo message (FOLDED) is the one
that remains.  Deeper subtrees change the signature on every press,
so they keep all three states.  Anything that is not local cycling
of a heading/item with children (prefix-arg global cycling, tables,
empty entries, body lines) runs plain `org-cycle' exactly once."
  (let ((target (and (not current-prefix-arg) (me/org--cycle-target))))
    (if (not (and target (nth 2 target)))
        (call-interactively #'org-cycle)
      (let ((before (me/org--visibility-signature (nth 0 target) (nth 1 target)))
            (status org-cycle-subtree-status))
        (call-interactively #'org-cycle)
        (when (and (not (eq status org-cycle-subtree-status))
                   (equal before
                          (me/org--visibility-signature (nth 0 target)
                                                        (nth 1 target))))
          (call-interactively #'org-cycle))))))

(defun me/org-tab-dwim ()
  "TAB: demote the heading subtree in insert state; else fold-cycle.
With meow in INSERT state and point on a heading line, demote the whole
subtree one heading level (one more `*'; child headings travel along).
Otherwise fold-cycle via `me/org--cycle-skip-redundant' (stock
`org-cycle', but flat subtrees toggle folded <-> shown in two
presses instead of visiting a redundant third state), so normal
state keeps its fold toggling."
  (interactive)
  (if (and (me/org--insert-state-p) (org-at-heading-p))
      (condition-case nil
          (org-demote-subtree)
        (error nil))
    (me/org--cycle-skip-redundant)))

(defun me/org-shifttab-dwim ()
  "S-TAB: promote/outdent in insert state; else global fold cycling.
With meow in INSERT state: on a heading, promote the whole subtree one
heading level (one fewer `*'; child headings travel along); on a
plain-list item, move the item tree out one indentation level
(`org-outdent-item-tree' rather than `org-outdent-item', which REFUSES
items with children).  In normal state: on a heading, cycle THAT
heading's subtree (first press folds it) instead of stock
`org-shifttab' global cycling, which collapses the whole buffer; off a
heading, fall back to stock `org-shifttab' global visibility cycling
(overview -> contents -> all).  Errors at the outermost level
(\='Cannot promote to level 0\=', \='Cannot outdent top-level items\=')
are swallowed so repeated tapping just stops."
  (interactive)
  (cond
   ((and (me/org--insert-state-p) (org-at-heading-p))
    (condition-case nil
        (org-promote-subtree)
      (error nil)))
   ((and (me/org--insert-state-p) (save-excursion (org-at-item-p)))
    (condition-case nil
        (org-outdent-item-tree)
      (error nil)))
   ((org-at-heading-p)
    (me/org--cycle-skip-redundant))
   (t
    (call-interactively #'org-shifttab))))

(defun me/org-fold-all ()
  "Fold the ENTIRE file to top-level headings, wherever point is.
`org-fold-hide-sublevels' with level 1 hides every heading and body
below the top level no matter where point is or which meow state is
active.  Deterministic: repeated presses stay folded (S-TAB global
cycling instead rotates overview -> contents -> show all).  Bound to
`SPC m f' (keybinds.el)."
  (interactive)
  (org-fold-hide-sublevels 1))

(defun me/org-unfold-all ()
  "Unfold the ENTIRE buffer: headings, blocks, and drawers.
The mirror of `me/org-fold-all' (`SPC m f')."
  (interactive)
  (org-fold-show-all '(headings blocks drawers)))

(defun me/org-open-at-point-same-window ()
  "Like `org-open-at-point' but open file links in the CURRENT window.
Stock `C-c C-o' (and mouse clicks) keep org's default of a new
window/split; this is the same-window counterpart, bound to `C-c C-O'
(Ctrl+Shift+O, bound in both GUI event spellings -- see the keymap
comments below).  Temporarily rebinds `org-link-frame-setup' for file links
to plain `find-file' for the duration of the single open."
  (interactive)
  (let ((org-link-frame-setup '((file . find-file))))
    (org-open-at-point)))

(defun me/org-insert-drawer (name)
  "Insert an org `:NAME:' drawer at point, point on the middle line.

NAME is upcased.  Leaves, e.g. for NAME = PROPERTIES,

  :PROPERTIES:
  POINT
  :END:

so the next line typed lands inside the drawer (`:name: value:' for
properties, clock lines for LOGBOOK).  Placement mirrors
`org-insert-structure-template': mid-line the drawer breaks the line
first; indentation matches the current column.  Reachable from the
structure-template picker (`C-c C-,', `p' / `l') via the advice below,
or directly with `M-x me/org-insert-drawer'."
  (interactive "sDrawer name: ")
  (setq name (upcase name))
  (let ((column (current-indentation)))
    ;; Same bol-vs-mid-line rule as `org-insert-structure-template':
    ;; at bol (or on a whitespace-only line) insert here, else break.
    (unless (save-excursion (skip-chars-backward " \t") (bolp))
      (insert "\n"))
    (indent-to column)
    (insert ":" name ":\n")
    (indent-to column)
    (insert "\n")
    ;; Point now sits on the blank middle line's successor (the :END:
    ;; line); keep that anchor while :END: goes in, then step back up.
    (indent-to column)
    (save-excursion
      (insert ":END:")
      (if (looking-at "[ \t]*$") (replace-match "")
        (insert "\n"))
      (when (and (eobp) (not (bolp))) (insert "\n")))
    (forward-line -1)
    (end-of-line)))

(defun me/org-insert-structure-template--drawers (orig type)
  "Route the structure templates `p'/`l' to real drawers.
AROUND advice for `org-insert-structure-template'.  The stock command
renders every `org-structure-template-alist' entry as a `#+begin_foo'
special block; properties and logbooks only work as DRAWERS, so those
names bypass the stock block inserter and call
`me/org-insert-drawer'.  Everything else passes through, including
`L' (export latex, moved off `l' -- see the org use-package
`:config')."
  (pcase type
    ((or "p" "properties") (me/org-insert-drawer "PROPERTIES"))
    ((or "l" "logbook")    (me/org-insert-drawer "LOGBOOK"))
    (_ (funcall orig type))))

(with-eval-after-load 'org
  (require 'org-list)
  ;; Cmd-Enter / Cmd-Shift-Enter -> always a `*' headline (below / above).
  (define-key org-mode-map (kbd "s-<return>")   #'me/org-insert-headline-below)
  (define-key org-mode-map (kbd "s-S-<return>") #'me/org-insert-headline-above)
  ;; Opt-Return / Opt-Shift-Return -> always a `- ' dash item (below / above).
  ;; These override org's stock `org-meta-return' / `org-insert-todo-heading'.
  (define-key org-mode-map (kbd "M-<return>")   #'me/org-insert-dash-below)
  (define-key org-mode-map (kbd "M-S-<return>") #'me/org-insert-dash-above)
  ;; Shift-Return -> insert a continuation line for the current item (no new
  ;; bullet), so more content can be appended to the same item.
  (define-key org-mode-map (kbd "S-<return>")   #'me/org-insert-continuation-below)
  (advice-add 'org-return :around #'me/org--return-continue-list)
  ;; Structure-template picker (`C-c C-,', meow `SPC c C-,'): `p' inserts a
  ;; `:PROPERTIES:' drawer and `l' a `:LOGBOOK:' drawer (see the defuns
  ;; above and the alist entries in the org use-package `:config', which
  ;; also move export latex from `l' to `L'); everything else is stock.
  (advice-add 'org-insert-structure-template :around
              #'me/org-insert-structure-template--drawers)
  ;; Timestamps: `C-c .' -> INACTIVE [YYYY-MM-DD], `C-c >' (shift-.) ->
  ;; active <YYYY-MM-DD>.  Swapped from org's stock bindings (`C-c .' active,
  ;; `C-c !' inactive) so the common case (inactive, via `SPC c .') sits on the
  ;; unshifted key; `SPC c >' / `C-c >' still inserts the active form.
  (define-key org-mode-map (kbd "C-c .") #'org-timestamp-inactive)
  (define-key org-mode-map (kbd "C-c >") #'org-timestamp)
  ;; Tab / Shift-Tab -> state-aware indent + fold cycling (see
  ;; `me/org-tab-dwim' / `me/org-shifttab-dwim' just above).  org-mode-map
  ;; binds BOTH `<backtab>' and the raw `S-TAB' integer event to
  ;; `org-shifttab' (some terminals/GUIs deliver one spelling, some the
  ;; other) and TAB in several spellings to `org-cycle', so every variant
  ;; is overridden.
  ;; `C-c C-O' (Ctrl+Shift+O) -> open the link at point in the CURRENT
  ;; window; `C-c C-o' stays stock (`org-open-at-point', another window).
  ;; NOTE: `(kbd "C-c C-O")' is NOT Ctrl+Shift+O -- kbd folds case on
  ;; control characters, so it equals (kbd "C-c C-o") and would silently
  ;; CLOBBER stock link opening (this exact bug shipped once).  GUI ports
  ;; deliver Ctrl+Shift+letter in one of two spellings: shift folded into
  ;; the uppercase char `(control ?O)' (NS/macOS), or an explicit shift
  ;; modifier `C-S-o' (X11/terminal-ish).  Bind BOTH; neither equals [3 15].
  (define-key org-mode-map (vector ?\C-c (list 'control ?O))
              #'me/org-open-at-point-same-window)
  (define-key org-mode-map (kbd "C-c C-S-o")
              #'me/org-open-at-point-same-window)
  (define-key org-mode-map (kbd "TAB")       #'me/org-tab-dwim)
  (define-key org-mode-map (kbd "<tab>")     #'me/org-tab-dwim)
  (define-key org-mode-map (kbd "<backtab>") #'me/org-shifttab-dwim)
  (define-key org-mode-map (kbd "S-TAB")     #'me/org-shifttab-dwim)
  (define-key org-mode-map (kbd "S-<tab>")   #'me/org-shifttab-dwim))

(with-eval-after-load 'meow-command
  (advice-add 'meow-open-below :around #'me/org--meow-open-below-continue))

(provide 'org-setup)
