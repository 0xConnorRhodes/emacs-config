;;; keybinds-test.el --- ERT tests for meow line-selection helpers -*- lexical-binding: t; -*-
;;;
;;; Exercises the dwim line helpers in keybinds.el against a real meow.
;;; The (use-package meow ...) form in keybinds.el is stubbed so we do
;;; not re-run meow-setup / meow-global-mode.
;;;
;;; Run from the repo:
;;;   emacs --batch --eval "(package-initialize)" -L configs/emacs/lisp \
;;;     -l configs/emacs/lisp/keybinds-test.el -f ert-run-tests-batch-and-exit

(require 'ert)
(require 'package)
(package-initialize)

(unless (require 'meow nil t)
  (error "meow is not installed; cannot run keybinds-test"))

;; Skip keybinds' (use-package meow ...) — helpers under test are
;; defined above that form.
(defmacro use-package (&rest _) nil)
(require 'keybinds)

(defun keybinds-test--line-count (beg end)
  "Number of buffer lines overlapping BEG..END."
  (count-lines beg end))

(defun keybinds-test--select-lines (type n)
  "Select N lines from point as a meow line selection of TYPE (`expand' or `select')."
  (let* ((beg (line-beginning-position))
         (end (save-excursion
                (forward-line (1- n))
                (line-end-position))))
    (thread-first
      (meow--make-selection (cons type 'line) beg end)
      (meow--select t))))

(defmacro keybinds-test-with-lines (&rest body)
  "Run BODY in a temp buffer with five numbered lines and an active mark."
  `(with-temp-buffer
     (insert "one\ntwo\nthree\nfour\nfive\n")
     (goto-char (point-min))
     (transient-mark-mode 1)
     ,@body))

(ert-deftest keybinds-line-selection-p-expand-and-select ()
  "Both expand.line (f/A) and select.line (digit hints) count as line-wise."
  (keybinds-test-with-lines
   (keybinds-test--select-lines 'expand 1)
   (should (equal (meow--selection-type) '(expand . line)))
   (should (meow-line-selection-p))
   (keybinds-test--select-lines 'select 3)
   (should (equal (meow--selection-type) '(select . line)))
   (should (meow-line-selection-p))))

(ert-deftest keybinds-next-dwim-keeps-select-line-after-expand ()
  "After a digit-hint (select.line) selection, k adds a line instead of cancelling."
  (keybinds-test-with-lines
   (keybinds-test--select-lines 'select 3)
   (should (equal (meow--selection-type) '(select . line)))
   (let ((beg (region-beginning))
         (end (region-end)))
     (should (= 3 (keybinds-test--line-count beg end)))
     (meow-next-dwim 1)
     (should (use-region-p))
     (should (meow-line-selection-p))
     (should (= beg (region-beginning)))
     (should (> (region-end) end))
     (should (= 4 (keybinds-test--line-count (region-beginning) (region-end)))))))

(ert-deftest keybinds-prev-dwim-shrinks-select-line-after-expand ()
  "After a digit-hint (select.line) selection, i shrinks back toward the original line."
  (keybinds-test-with-lines
   (keybinds-test--select-lines 'select 3)
   (let ((end (region-end)))
     (meow-prev-dwim 1)
     (should (use-region-p))
     (should (meow-line-selection-p))
     (should (< (region-end) end))
     (should (= 2 (keybinds-test--line-count (region-beginning) (region-end)))))))

(ert-deftest keybinds-next-dwim-still-extends-expand-line ()
  "Plain f (no digits) then k still grows, as A already did."
  (keybinds-test-with-lines
   (meow-line 1)
   (should (equal (meow--selection-type) '(expand . line)))
   (meow-next-dwim 1)
   (should (use-region-p))
   (should (equal (meow--selection-type) '(expand . line)))
   (should (= 2 (keybinds-test--line-count (region-beginning) (region-end))))))

(ert-deftest keybinds-next-dwim-without-selection-moves ()
  "With no line selection, k is plain meow-next (no region)."
  (keybinds-test-with-lines
   (let ((start (point)))
     (meow-next-dwim 1)
     (should-not (use-region-p))
     (should-not (meow-line-selection-p))
     (should (> (point) start)))))

(ert-deftest keybinds-prev-expand-dwim-cancels-line-selection ()
  "Capital I drops a line selection and moves up."
  (keybinds-test-with-lines
   (keybinds-test--select-lines 'expand 3)
   (let ((start (point)))
     (meow-prev-expand-dwim 1)
     (should-not (use-region-p))
     (should-not (meow-line-selection-p))
     (should (< (point) start)))))

(ert-deftest keybinds-next-expand-dwim-cancels-line-selection ()
  "Capital K drops a line selection and moves down."
  (keybinds-test-with-lines
   (keybinds-test--select-lines 'expand 3)
   (let ((start (point)))
     (meow-next-expand-dwim 1)
     (should-not (use-region-p))
     (should-not (meow-line-selection-p))
     (should (> (point) start)))))

(ert-deftest keybinds-prev-dwim-stays-sticky ()
  "Lowercase i still grows/shrinks a line selection."
  (keybinds-test-with-lines
   (keybinds-test--select-lines 'expand 3)
   (meow-prev-dwim 1)
   (should (use-region-p))
   (should (meow-line-selection-p))
   (should (= 2 (keybinds-test--line-count (region-beginning) (region-end))))))

(ert-deftest keybinds-next-dwim-stays-sticky ()
  "Lowercase k still grows a line selection."
  (keybinds-test-with-lines
   (keybinds-test--select-lines 'expand 3)
   (meow-next-dwim 1)
   (should (use-region-p))
   (should (meow-line-selection-p))
   (should (= 4 (keybinds-test--line-count (region-beginning) (region-end))))))

(ert-deftest keybinds-line-extend-promotes-select-to-expand ()
  "Extending a select.line region re-marks it expandable, without resetting to one line."
  (keybinds-test-with-lines
   (keybinds-test--select-lines 'select 3)
   (meow-line-extend 1)
   (should (equal (meow--selection-type) '(expand . line)))
   (should (= 4 (keybinds-test--line-count (region-beginning) (region-end))))))

(ert-deftest keybinds-find-note-lists-vcs-ignored-files ()
  "A VCS-ignored folder in the vault still appears in the picker.
Regression test: a global gitignore entry naming a vault folder made
`me/find-note' list every folder except that one."
  (skip-unless (executable-find "fd"))
  (skip-unless (executable-find "git"))
  (let* ((dir (make-temp-file "find-note-test" t))
         (tasks (expand-file-name "tasks" dir)))
    (unwind-protect
        (progn
          (make-directory tasks)
          (write-region "tasks\n" nil (expand-file-name ".gitignore" dir) nil 'silent)
          (write-region "x" nil (expand-file-name "example.org" tasks) nil 'silent)
          (write-region "y" nil (expand-file-name "top.org" dir) nil 'silent)
          (call-process "git" nil nil nil "-C" dir "init" "-q")
          (let ((files (me/find-note--files dir)))
            (should (member "top.org" files))
            (should (member "tasks/example.org" files))))
      (delete-directory dir t))))
