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
;;     -> insert a matching item below (same marker and indentation; a GFM
;;        `- [x] ' continues as a fresh unchecked `- [ ] ') WITHOUT ever
;;        splitting the current line
;;   plain RET, empty item (nothing after the bullet) at EOL
;;     -> exit the list: outdent one level when nested, or strip the
;;        bullet leaving a blank line at the top level (so a second RET
;;        leaves a blank separator, not another bullet)
;;   plain RET, point at/before the bullet
;;     -> stock behaviour: plain newline, the line splits at point and
;;        the item is pushed down -- NO new bullet
;;   off a list / inside a code block
;;     -> stock `markdown-enter-key' (newline + indent, table next row)
;;   C-u RET
;;     -> stock `markdown-enter-key' too (the raw-newline escape hatch)
;;   meow `D' (meow-open-below)
;;     -> insert a matching item below, then insert state

(declare-function markdown-code-block-at-point-p "markdown-mode")
(declare-function markdown-cur-list-item-bounds "markdown-mode")
(declare-function markdown-enter-key "markdown-mode")
(declare-function markdown-insert-list-item "markdown-mode")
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
    (if (or current-prefix-arg (not on-first-line))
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
         ;; Otherwise continue the list below, never splitting the line.
         (t
          (me/markdown--continue-item-below)))))))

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
  (define-key markdown-mode-map (kbd "RET") #'me/markdown-enter-continue-list))

(with-eval-after-load 'meow-command
  (advice-add 'meow-open-below :around #'me/markdown--meow-open-below-continue))

(provide 'markdown-setup)
;;; markdown-setup.el ends here
