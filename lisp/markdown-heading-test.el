;;; markdown-heading-test.el --- regression harness for org-style heading insertion -*- lexical-binding: t; -*-
;;;
;;; Exercises the REAL `me/markdown-insert-heading-below' / -above from
;;; markdown-setup.el against a table of buffer scenarios.  Model (org
;;; twins `me/org-insert-headline-below' / `-above' in
;;; lisp/org/org-setup.el):
;;;
;;;   s-RET     -> ATX heading BELOW the current line, level = enclosing
;;;                heading (sibling), never splits the line; on a heading
;;;                it lands after the whole section; blank line is used.
;;;   s-S-RET   -> same, ABOVE the current line.
;;;
;;; Run (markdown-mode lives in elpaca, so the harness locates it):
;;;
;;;   emacs --batch -L lisp -l lisp/markdown-heading-test.el

(require 'ert)

;; --- stand up the real markdown-setup.el in batch -----------------------
(require 'use-package)
;; markdown-mode lives in elpaca, not on the batch load path -- locate it at
;; COMPILE time too, else `batch-byte-compile' dies on the `require' below
;; (the compiler evaluates `require' but not arbitrary top-level forms).
(eval-and-compile
  (unless (locate-library "markdown-mode")
    (let ((dir (car (file-expand-wildcards
                     (expand-file-name "elpa/markdown-mode-*" user-emacs-directory)))))
      (unless dir (user-error "markdown-mode not found under elpa"))
      (add-to-list 'load-path dir))))
(require 'markdown-mode)
(require 'markdown-setup)

;; `meow-insert' only flips meow state; stub it so point stays put.
(defun meow-insert () )

;; --- runner -------------------------------------------------------------
(defvar me/md-h--failures 0
  "Count of failing cases in the current run.")

(defun me/md-h--prep (input)
  "Build a markdown-mode temp buffer from INPUT, point at the `|'."
  (insert input)
  (markdown-mode)
  (goto-char (point-min))
  (unless (search-forward "|" nil t)
    (user-error "no `|' sentinel in input"))
  (delete-char -1)
  ;; `markdown-heading' text properties (and heading match data) are
  ;; installed by syntax propertization (normally driven by font-lock;
  ;; in batch we run it by hand).
  (markdown-syntax-propertize (point-min) (point-max)))

(defun me/md-h--run (label command input expected)
  "Run COMMAND on a markdown buffer built from INPUT and assert EXPECTED.
INPUT contains a literal `|' marking where point starts (it is deleted
before COMMAND runs).  Prints PASS/FAIL and tallies failures."
  (with-temp-buffer
    (me/md-h--prep input)
    (funcall command)
    (let ((got (buffer-substring-no-properties (point-min) (point-max)))
          (pt  (point)))
      (if (equal got expected)
          (princ (format "PASS  %s\n" label))
        (setq me/md-h--failures (1+ me/md-h--failures))
        (princ (format "FAIL  %s\n      input:    %S\n      expected: %S\n      got:      %S\n      point:    %d\n"
                       label input expected got pt))))))

(defun me/md-h--run-point (label command input expected-char-before)
  "Like `me/md-h--run' but also assert the char before point."
  (with-temp-buffer
    (me/md-h--prep input)
    (funcall command)
    (let ((before (char-before (point))))
      (if (eq before expected-char-before)
          (princ (format "PASS  %s (point)\n" label))
        (setq me/md-h--failures (1+ me/md-h--failures))
        (princ (format "FAIL  %s (point): char-before=%S, want %S\n"
                       label before expected-char-before))))))

;;; --- s-RET: below -------------------------------------------------------
(me/md-h--run "no headings: level-1 below body line"
              #'me/markdown-insert-heading-below
              "foo|" "foo\n# ")
(me/md-h--run "mid-line body never splits"
              #'me/markdown-insert-heading-below
              "fo|o" "foo\n# ")
(me/md-h--run "body under level-2: sibling level-2 below"
              #'me/markdown-insert-heading-below
              "## a\nbody|" "## a\nbody\n## ")
(me/md-h--run "on heading: sibling after body text"
              #'me/markdown-insert-heading-below
              "## a\n|body\nnext" "## a\nbody\n## \nnext")
(me/md-h--run "on heading: sibling after whole subtree (children too)"
              #'me/markdown-insert-heading-below
              "# top|\nbody\n## kid\nkid body\n# next\n" "# top\nbody\n## kid\nkid body\n# \n# next\n")
(me/md-h--run "on heading: level-2 before same-level heading"
              #'me/markdown-insert-heading-below
              "## a|\n## b" "## a\n## \n## b")
(me/md-h--run "body line between siblings: level matches enclosing"
              #'me/markdown-insert-heading-below
              "# a\nbody\n## b\nsub|\n" "# a\nbody\n## b\nsub\n## \n")
(me/md-h--run "empty line: blank survives, heading below it (org parity)"
              #'me/markdown-insert-heading-below
              "## a\n\n|" "## a\n\n## ")
(me/md-h--run "whitespace-only line: cleared, heading ON it"
              #'me/markdown-insert-heading-below
              "## a\n  |\n" "## a\n## \n")
(me/md-h--run "setext heading counts for level (level 1)"
              #'me/markdown-insert-heading-below
              "Title\n=====\nbody|" "Title\n=====\nbody\n# ")
(me/md-h--run "heading inside code block skipped (level 1)"
              #'me/markdown-insert-heading-below
              "```\n# fake\n```\nbody|" "```\n# fake\n```\nbody\n# ")
(me/md-h--run "point ON code-block pseudo-heading: plain body line"
              #'me/markdown-insert-heading-below
              "```\n# fake|\n```" "```\n# fake\n# \n```")
(me/md-h--run-point "point lands right after prefix"
                    #'me/markdown-insert-heading-below
                    "foo|" ?\s)

;;; --- s-S-RET: above -----------------------------------------------------
(me/md-h--run "above body line: level-1 above"
              #'me/markdown-insert-heading-above
              "foo|" "# \nfoo")
(me/md-h--run "above under level-2: sibling level-2 above"
              #'me/markdown-insert-heading-above
              "## a\nbody|" "## a\n## \nbody")
(me/md-h--run "above on empty line: blank survives (org parity)"
              #'me/markdown-insert-heading-above
              "## a\n\n|" "## a\n\n## ")
(me/md-h--run "above mid-line body never splits"
              #'me/markdown-insert-heading-above
              "fo|o" "# \nfoo")
(me/md-h--run-point "above: point lands right after prefix"
                    #'me/markdown-insert-heading-above
                    "foo|" ?\s)

(princ (format "\n%d failure(s)\n" me/md-h--failures))
(kill-emacs (if (> me/md-h--failures 0) 1 0))
