;;; sessions-setup-test.el --- ERT tests for workspace ibuffer grouping -*- lexical-binding: t; -*-
;;;
;;; Run from the repo (needs the installed packages in ~/.emacs.d/elpa):
;;;   emacs --batch --eval "(package-initialize)" --eval "(require 'use-package)" \
;;;     -L configs/emacs/lisp -l configs/emacs/lisp/sessions-setup-test.el \
;;;     -f ert-run-tests-batch-and-exit
;;;
;;; Exercises `me/workspace-buffers' / `me/ibuffer-workspace-filter-groups'
;;; / `me/workspace-of-buffer' against a hand-built frame `tabs' parameter:
;;; current-tab membership reads the frame `buffer-list', other tabs read
;;; the `wc-bl' window-config entry tab-bar stores on switch-away (the same
;;; sources `tabspaces--local-buffer-p' uses).  Real tab switching is not
;;; possible in batch mode.

(require 'ert)
(require 'sessions-setup)

(defmacro me/test--with-tabs (tabs buffer-list &rest body)
  "Run BODY with frame `tabs'/`buffer-list' parameters set, then restored.
A macro so `should' forms in BODY stay unevaluated until the
parameters are installed."
  (declare (indent 2))
  `(let ((old-tabs (frame-parameter nil 'tabs))
         (old-bl (frame-parameter nil 'buffer-list)))
     (unwind-protect
         (progn
           (set-frame-parameter nil 'tabs ,tabs)
           (set-frame-parameter nil 'buffer-list ,buffer-list)
           ,@body)
       (set-frame-parameter nil 'tabs old-tabs)
       (set-frame-parameter nil 'buffer-list old-bl))))

(ert-deftest me/workspace-buffers-reads-current-and-wc-bl ()
  (let* ((a (get-buffer-create " *ws-a*"))
         (b (get-buffer-create " *ws-b*")))
    (me/test--with-tabs
     `((current-tab (name . "cur") (explicit-name . t))
       (tab (name . "other") (wc-bl . ,(list a b))))
     (list a)
     (should (equal (me/workspace-buffers "cur") (list a)))
     (should (equal (me/workspace-buffers "other") (list a b)))
     (should (null (me/workspace-buffers "nonexistent"))))))

(ert-deftest me/ibuffer-workspace-filter-groups-order-and-predicates ()
  (let* ((a (get-buffer-create " *ws-a*"))
         (b (get-buffer-create " *ws-b*"))
         (c (get-buffer-create " *ws-c*")) ; in no workspace
         groups other-filter cur-filter)
    (me/test--with-tabs
     `((tab (name . "other") (wc-bl . ,(list a b)))
       (current-tab (name . "cur") (explicit-name . t)))
     (list b) ; b is in both; current workspace claims it (first match)
     (setq groups (me/ibuffer-workspace-filter-groups))
     ;; Current workspace is the first group; Agenda catch-all is last.
     (should (equal (mapcar #'car groups) '("cur" "other" "Agenda")))
     ;; Each group is ((name (predicate . FORM))) — extract the forms.
     (setq cur-filter (cdr (cadr (car groups)))
           other-filter (cdr (cadr (cadr groups))))
     ;; Predicates evaluate with the candidate buffer current.
     (should (with-current-buffer b (eval cur-filter t)))
     (should-not (with-current-buffer a (eval cur-filter t)))
     (should (with-current-buffer a (eval other-filter t)))
     (should-not (with-current-buffer c (eval other-filter t))))))

(ert-deftest me/workspace-of-buffer-finds-owner ()
  (let* ((a (get-buffer-create " *ws-a*"))
         (b (get-buffer-create " *ws-b*")))
    (me/test--with-tabs
     `((current-tab (name . "cur") (explicit-name . t))
       (tab (name . "other") (wc-bl . ,(list a b))))
     (list a)
     (should (equal (me/workspace-of-buffer " *ws-a*") "cur"))
     (should (equal (me/workspace-of-buffer " *ws-b*") "other"))
     (should (null (me/workspace-of-buffer " *ws-c*"))))))
