;;; markdown-setup.el --- Markdown / GFM editing -*- lexical-binding: t; -*-
;;;
;;; `markdown-mode' provides markup fontification (headings, bold,
;;; italic, lists, links, code spans).  `gfm-mode' is the GitHub-flavored
;;; variant, used here for README files so tables / task-list checkboxes /
;;; strikethrough light up.  `markdown-italic-underscore' swaps the
;;; delimiter roles so `_..._' is italic and `*...*' is bold (GFM
;;; convention, matching how GitHub renders).

(use-package markdown-mode
  :mode (("\\.\\(?:md\\|markdown\\)\\'" . markdown-mode)
         ("README\\.md\\'" . gfm-mode))
  :custom
  (markdown-italic-underscore t))

;;; --- org-style list continuation ----------------------------------------
;; Plain RET and meow `D' (meow-open-below) continue the list under point
;; exactly like the org setup does (see lisp/org/org-setup.el, section
;; "bullet continuation" -- learnings/org-bullet-continuation.md):
;;
;;   plain RET, point RIGHT of the bullet
;;     -> continue the list: at EOL a matching item opens below; mid-line
;;        the item SPLITS at point and the second half becomes the new
;;        item (same marker and indentation; a GFM `- [x] ' continues as
;;        a fresh unchecked `- [ ] '; ordered lists enumerate)
;;   plain RET, empty item (nothing after the bullet) at EOL
;;     -> exit the list: outdent one level when nested, or strip the
;;        bullet leaving a blank line at the top level (so a second RET
;;        leaves a blank separator, not another bullet)
;;   plain RET, point at/before the bullet
;;     -> stock behaviour: plain newline, the line splits at point and
;;        the item is pushed down -- NO new bullet
;;   off a list / inside a code block
;;     -> stock `markdown-enter-key' (newline + indent, table next row)
;;   meow `D' (meow-open-below)
;;     -> insert a matching item below, then insert state

(declare-function markdown-back-to-heading-over-code-block "markdown-mode")
(declare-function markdown-code-block-at-point-p "markdown-mode")
(declare-function markdown-cur-list-item-bounds "markdown-mode")
(declare-function markdown-end-of-subtree "markdown-mode")
(declare-function markdown-enter-key "markdown-mode")
(declare-function markdown-heading-at-point "markdown-mode")
(declare-function markdown-insert-list-item "markdown-mode")
(declare-function markdown-outline-level "markdown-mode")
(declare-function meow-insert "meow-command")
(defvar markdown-list-indent-width)
(defvar markdown-mode-map)

(defun me/markdown--continue-item-below ()
  "Insert a list item below the current one, matching marker and indent.
Move to end of line first so the current line is never split.  Delegates
to `markdown-insert-list-item', which copies the marker (`-', `*', `+',
numbered), the indentation, and turns a GFM checkbox into a fresh
unchecked one.  Point ends up right after the new prefix.  Passes ARG = 1
explicitly: upstream compares ARG to 4 unguarded, so a plain nil-arg call
would crash -- only an interactive prefix-style call is safe without it."
  (end-of-line)
  (markdown-insert-list-item 1))

(defun me/markdown-enter-continue-list ()
  "RET that continues the list under point, org-style.
See the file commentary above for the full model.  Empty-item exit
deletes only through `line-end-position' so the newline survives and
any content below keeps its own line (learnings/org-bullet-continuation.md
gotcha #8)."
  (interactive)
  (let* ((bounds (and (not (markdown-code-block-at-point-p))
                      (markdown-cur-list-item-bounds)))
         ;; Only treat this as list continuation when point is on the
         ;; item's FIRST line -- org's `org-at-item-p' only matches lines
         ;; that start with a bullet, so RET on a wrapped continuation
         ;; line stays a plain newline there too.
         (on-first-line (and bounds (= (line-beginning-position)
                                       (nth 0 bounds)))))
    (if (not on-first-line)
        (markdown-enter-key)
      (let* ((beg (nth 0 bounds))
             (indent (nth 2 bounds))
             (nonlist-indent (nth 3 bounds))
             (checkbox (nth 5 bounds))
             (bullet-start (+ beg indent))
             ;; Empty item, LINE-based: nothing between the end of the
             ;; prefix and EOL.  The stock enter-key formula
             ;; `(= (- end beg) (+ nonlist-indent (length checkbox)))'
             ;; compares against the whole ITEM's extent -- and `end'
             ;; spans every wrapped/continuation line of the item, so an
             ;; empty first line followed by any text reads as non-empty
             ;; and RET would keep inserting bullets instead of exiting.
             (empty-p (and (eolp)
                           (= (line-end-position)
                              (+ beg nonlist-indent (length checkbox))))))
        (cond
         ;; Point at/before the bullet: plain newline, no new bullet.
         ((<= (point) bullet-start)
          (markdown-enter-key))
         ;; Empty item: exit the list.  Nested -> outdent one level (the
         ;; same dedent step `markdown-insert-list-item' with C-u uses);
         ;; top-level -> strip the bullet, leaving a blank line.
         (empty-p
          (if (> indent 0)
              (save-excursion
                (beginning-of-line)
                (delete-region (point) (+ (point) indent))
                (indent-to (max (- indent markdown-list-indent-width) 0)))
            (delete-region (line-beginning-position)
                           (line-end-position))))
         ;; Otherwise continue the list.  At EOL that is a fresh item
         ;; below; mid-line `markdown-insert-list-item' splits AT POINT
         ;; (its non-blank branch does `newline' before inserting the
         ;; marker), so the second half of the line becomes the new item
         ;; with marker/indent carried over.
         (t
          (if (eolp)
              (me/markdown--continue-item-below)
            (markdown-insert-list-item 1))))))))

(defun me/markdown--meow-open-below-continue (orig)
  "Continue markdown lists when opening a line below with `meow-open-below'.
`ORIG' is the original `meow-open-below'.  On a list item, insert a
matching item below and enter insert state; otherwise behave normally.
Mirror of `me/org--meow-open-below-continue' in lisp/org/org-setup.el."
  (if (or (not (derived-mode-p 'markdown-mode))
          (not (markdown-cur-list-item-bounds)))
      (funcall orig)
    (me/markdown--continue-item-below)
    (meow-insert)))

(with-eval-after-load 'markdown-mode
  ;; gfm-mode-map inherits markdown-mode-map, so one binding covers both.
  (define-key markdown-mode-map (kbd "RET") #'me/markdown-enter-continue-list)
  ;; Cmd-Enter / Cmd-Shift-Enter -> ATX heading (below / above), org twins.
  (define-key markdown-mode-map (kbd "s-<return>")   #'me/markdown-insert-heading-below)
  (define-key markdown-mode-map (kbd "s-S-<return>") #'me/markdown-insert-heading-above))

;;; --- org-style Cmd-Enter heading insertion ------------------------------
;; `s-RET' (Cmd-Enter) and `s-S-RET' (Cmd-Shift-Enter) insert ATX headings
;; below / above point with the same behaviour as the org setup's
;; `me/org-insert-headline-below' / `-above' (lisp/org/org-setup.el) so
;; muscle memory transfers between org and markdown buffers:
;;
;;   new heading level = the ENCLOSING heading's level (sibling), level 1
;;     outside any heading; never splits the current line
;;   on a heading -> the sibling lands AFTER the whole section (body text
;;     + nested sub-headings), not between the title and its body
;;   on a blank line -> the heading is placed ON that line (whitespace
;;     cleared, since `#' must sit at column 0)

(defun me/markdown--blank-line-p ()
  "Return non-nil if the current line is empty or whitespace-only."
  (save-excursion
    (beginning-of-line)
    (looking-at-p "[ \t]*$")))

(defun me/markdown--heading-prefix ()
  "Return the `#'-and-space prefix for a new heading at point.
Sibling-level parity with org's `me/org--headline-prefix': the level of
the ENCLOSING heading (headings inside code blocks are skipped), level
1 outside any heading.  ATX headings only; setext underlines still
count for the level via `markdown-outline-level', but the inserted
heading is always `#'-style."
  (save-excursion
    (let ((level (if (markdown-back-to-heading-over-code-block nil t)
                     (markdown-outline-level)
                   1)))
      (concat (make-string level ?#) " "))))

(defun me/markdown-insert-heading-below ()
  "Insert an ATX heading below the current line, never splitting it.
Bound to `s-RET' (Cmd-Enter); markdown twin of
`me/org-insert-headline-below'.  The level matches the enclosing
heading.  On a heading the new sibling is inserted AFTER the whole
section (body text + nested sub-headings), mirroring
`org-insert-heading-respect-content'.  On a blank line the heading is
placed ON that line."
  (interactive)
  (let ((prefix (me/markdown--heading-prefix)))
    (cond
     ;; On a heading: jump past the whole section (body + sub-headings)
     ;; so the sibling lands below it, not between title and body.
     ((markdown-heading-at-point)
      (markdown-end-of-subtree t)
      (insert "\n"))
     ((me/markdown--blank-line-p)
      (delete-region (line-beginning-position) (line-end-position)))
     (t
      (end-of-line)
      (insert "\n")))
    (insert prefix))
  (meow-insert))

(defun me/markdown-insert-heading-above ()
  "Insert an ATX heading above the current line, never splitting it.
Bound to `s-S-RET' (Cmd-Shift-Enter), the above-mirror of
`me/markdown-insert-heading-below'.  The level matches the enclosing
heading.  On a blank line the heading is placed ON that line."
  (interactive)
  (let ((prefix (me/markdown--heading-prefix)))
    (cond
     ((me/markdown--blank-line-p)
      (delete-region (line-beginning-position) (line-end-position))
      (insert prefix))
     (t
      (beginning-of-line)
      (insert prefix "\n")
      (forward-line -1)
      (end-of-line))))
  (meow-insert))

(with-eval-after-load 'meow-command
  (advice-add 'meow-open-below :around #'me/markdown--meow-open-below-continue))

(provide 'markdown-setup)
;;; markdown-setup.el ends here
