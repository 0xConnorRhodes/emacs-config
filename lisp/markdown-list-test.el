;;; markdown-list-test.el --- regression harness for markdown list continuation -*- lexical-binding: t; -*-
;;;
;;; Exercises the REAL functions in markdown-setup.el against a table of
;;; buffer scenarios.  Model:
;;;
;;;   plain RET, point right of the bullet -> continue the list: at EOL a
;;;     matching item opens below; mid-line the item splits at point and
;;;     the second half gets the marker (checkbox -> fresh unchecked,
;;;     ordered enumerates)
;;;   plain RET, empty item at EOL        -> exit (outdent nested / strip)
;;;   plain RET, point at/before bullet   -> stock enter key (plain newline)
;;;   off-list / code block         -> stock `markdown-enter-key'
;;;   meow `D' (meow-open-below)          -> continue the list, never split
;;;
;;; Run (markdown-mode lives in elpaca, so the harness locates it):
;;;
;;;   emacs --batch -L lisp -l lisp/markdown-list-test.el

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
(defvar me/md-list--failures 0
  "Count of failing cases in the current run.")

(defun me/md-list--prep (input)
  "Build a markdown-mode temp buffer from INPUT, point at the `|'."
  (insert input)
  (markdown-mode)
  (goto-char (point-min))
  (unless (search-forward "|" nil t)
    (user-error "no `|' sentinel in input"))
  (delete-char -1)
  ;; `markdown-cur-list-item-bounds' reads `markdown-list-item' text
  ;; properties installed by syntax propertization (normally driven by
  ;; font-lock; in batch we run it by hand).
  (markdown-syntax-propertize (point-min) (point-max)))

(defun me/md-list--run (label command input expected)
  "Run COMMAND on a markdown buffer built from INPUT and assert EXPECTED.
INPUT contains a literal `|' marking where point starts (it is deleted
before COMMAND runs).  Prints PASS/FAIL and tallies failures."
  (with-temp-buffer
    (me/md-list--prep input)
    (funcall command)
    (let ((got (buffer-substring-no-properties (point-min) (point-max)))
          (pt  (point)))
      (if (equal got expected)
          (princ (format "PASS  %s\n" label))
        (setq me/md-list--failures (1+ me/md-list--failures))
        (princ (format "FAIL  %s\n      input:    %S\n      expected: %S\n      got:      %S\n      point:    %d\n"
                       label input expected got pt))))))

(defun me/md-list--run-point (label command input expected-char-before)
  "Like `me/md-list--run' but also assert the char before point."
  (with-temp-buffer
    (me/md-list--prep input)
    (funcall command)
    (let ((before (char-before (point))))
      (if (eq before expected-char-before)
          (princ (format "PASS  %s (point)\n" label))
        (setq me/md-list--failures (1+ me/md-list--failures))
        (princ (format "FAIL  %s (point): char-before=%S, want %S\n"
                       label before expected-char-before))))))

;;; --- plain RET: continuation -------------------------------------------
(me/md-list--run "dash at EOL continues"
                 #'me/markdown-enter-continue-list
                 "- foo|" "- foo\n- ")
(me/md-list--run "dash mid-line splits at point"
                 #'me/markdown-enter-continue-list
                 "- fo|o" "- fo\n- o")
(me/md-list--run "dash mid-line splits at word boundary"
                 #'me/markdown-enter-continue-list
                 "- foo |bar" "- foo \n- bar")
(me/md-list--run "star marker matched"
                 #'me/markdown-enter-continue-list
                 "* foo|" "* foo\n* ")
(me/md-list--run "plus marker matched"
                 #'me/markdown-enter-continue-list
                 "+ foo|" "+ foo\n+ ")
(me/md-list--run "checkbox continues unchecked"
                 #'me/markdown-enter-continue-list
                 "- [x] foo|" "- [x] foo\n- [ ] ")
(me/md-list--run "ordered list enumerates"
                 #'me/markdown-enter-continue-list
                 "1. foo|" "1. foo\n2. ")
(me/md-list--run "ordered mid-line split enumerates"
                 #'me/markdown-enter-continue-list
                 "1. foo |bar" "1. foo \n2. bar")
(me/md-list--run "checkbox mid-line split continues unchecked"
                 #'me/markdown-enter-continue-list
                 "- [x] foo |bar" "- [x] foo \n- [ ] bar")
(me/md-list--run "indent preserved (nested)"
                 #'me/markdown-enter-continue-list
                 "- foo\n  - bar|" "- foo\n  - bar\n  - ")
(me/md-list--run-point "point lands right after prefix"
                       #'me/markdown-enter-continue-list
                       "- foo|" ?\s)
(me/md-list--run "gfm-mode continues too"
                 (lambda ()
                   (interactive)
                   (gfm-mode)
                   (me/markdown-enter-continue-list))
                 "- foo|" "- foo\n- ")

;;; --- plain RET: exit paths ---------------------------------------------
(me/md-list--run "empty top-level item strips to blank line"
                 #'me/markdown-enter-continue-list
                 "- |" "")
(me/md-list--run "empty item exit keeps content below its own line"
                 #'me/markdown-enter-continue-list
                 "- |\nbar" "\nbar")
(me/md-list--run "empty nested item outdents one level"
                 #'me/markdown-enter-continue-list
                 "- foo\n  - |" "- foo\n- ")
(me/md-list--run "empty nested checkbox outdents whole prefix"
                 #'me/markdown-enter-continue-list
                 "- foo\n  - [ ]|" "- foo\n- [ ]")

;;; --- plain RET: stock fallbacks ----------------------------------------
(me/md-list--run "point before bullet: plain newline, no bullet"
                 #'me/markdown-enter-continue-list
                 "|- foo" "\n- foo")
(me/md-list--run "point after bullet char: split (keeps old space)"
                 #'me/markdown-enter-continue-list
                 "-| foo" "-\n-  foo")
(me/md-list--run "point on prefix space: item opens above content"
                 #'me/markdown-enter-continue-list
                 "- |foo" "- \n- foo")
(me/md-list--run "wrapped continuation line: stock newline"
                 #'me/markdown-enter-continue-list
                 "- foo\n  bar|" "- foo\n  bar\n  ")
(me/md-list--run "off-list: stock newline"
                 #'me/markdown-enter-continue-list
                 "foo|" "foo\n")
(me/md-list--run "code block: no continuation"
                 #'me/markdown-enter-continue-list
                 "```\n- foo|\n```" "```\n- foo\n\n```")

;;; --- meow D (meow-open-below) ------------------------------------------
(me/md-list--run "D continues the list"
                 (lambda ()
                   (me/markdown--meow-open-below-continue
                    (lambda () (error "fell through on a list item"))))
                 "- fo|o" "- foo\n- ")
(me/md-list--run "D falls through off-list"
                 (lambda ()
                   (me/markdown--meow-open-below-continue
                    (lambda () (insert "ORIG"))))
                 "fo|o" "foORIGo")
(me/md-list--run "D falls through in org buffer"
                 (lambda ()
                   (org-mode)
                   (me/markdown--meow-open-below-continue
                    (lambda () (insert "ORIG"))))
                 "fo|o" "foORIGo")

;;; --- two-RET exit sequence ---------------------------------------------
;; First RET on an empty item leaves a blank line; second RET (now
;; off-list) inserts a plain newline -- the blank separator survives.
(with-temp-buffer
  (me/md-list--prep "- |\nbar")
  (me/markdown-enter-continue-list)
  (me/markdown-enter-continue-list)
  (let ((got (buffer-substring-no-properties (point-min) (point-max))))
    (if (equal got "\n\nbar")
        (princ "PASS  two RETs leave blank separator\n")
      (setq me/md-list--failures (1+ me/md-list--failures))
      (princ (format "FAIL  two RETs leave blank separator\n      got: %S\n" got)))))

(princ (format "\n%d failure(s)\n" me/md-list--failures))
(kill-emacs (if (> me/md-list--failures 0) 1 0))
