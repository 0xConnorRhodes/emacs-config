;;; org-cycle-test.el --- ERT tests for org TAB fold cycling -*- lexical-binding: t; -*-
;;;
;;; Exercises `me/org-tab-dwim' / `me/org--cycle-skip-redundant' in
;;; org-setup.el: TAB on a heading or list item whose children are
;;; flat (no grandchildren, no child body/continuation, so stock
;;; org's CHILDREN and SUBTREE views are identical) must toggle
;;; folded <-> shown in two presses, while a subtree with deeper
;;; structure keeps the three stock states.
;;;
;;; Fold state in batch Emacs (no redisplay): a position is folded
;;; when its `invisible' char property is non-nil.  org-fold sets it
;;; via text properties or overlays depending on
;;; `org-fold-core-style'; `get-char-property' reads both, and
;;; `org-fold-folded-p' is org's own predicate on top of it.  The
;;; tests below collect the buffer's invisible positions as a
;;; signature: two cycle states with the same signature render
;;; identically, so a press that leaves the signature unchanged was
;;; a no-op press.
;;;
;;; Run from configs/emacs (same convention as org-bullet-test.el):
;;;
;;;   emacs --batch -L lisp -L lisp/org -l lisp/org/org-cycle-test.el \
;;;     -f ert-run-tests-batch-and-exit

(require 'ert)

;; --- stand up the real org-setup.el in batch ---------------------------
;; Keep the agenda file walk in org-setup's :config out of any real
;; notes vault (it walks $NOTES_DIR recursively at load).
(setenv "NOTES_DIR" (make-temp-file "org-cycle-test-notes" t))
(require 'org)
(require 'org-list)
(require 'org-element)
(provide 'org-re-reveal)            ; not present under elpaca in batch
(require 'org-setup)
(setq org-blank-before-new-entry '((heading . nil) (plain-list-item . nil)))

;; `meow-insert' only flips meow state; stub it so point stays put.
(defun meow-insert () )
;; Batch has no meow: point is never in insert state, so
;; `me/org-tab-dwim' takes its fold-cycling branch.
(unless (fboundp 'meow-insert-mode-p)
  (defun meow-insert-mode-p () nil))

;; --- helpers ------------------------------------------------------------
(defun org-cycle-test--signature ()
  "List of invisible positions in the current buffer.
The fold-state signature: equal signatures render identically."
  (let ((pos (point-min)) sig)
    (while (< pos (point-max))
      (when (get-char-property pos 'invisible) (push pos sig))
      (setq pos (1+ pos)))
    (nreverse sig)))

(defun org-cycle-test--pos-of (text)
  "Buffer position of the first char of TEXT."
  (save-excursion (goto-char (point-min)) (search-forward text) (- (point) (length text))))

(defun org-cycle-test--press (&optional arg)
  "Simulate one TAB press of `me/org-tab-dwim' (with prefix ARG).
Mirrors the command loop, which is what stock `org-cycle' keys its
children -> subtree transition on: `this-command' is the dwim
command during the press and becomes `last-command' after it."
  (let ((current-prefix-arg arg))
    (setq this-command 'me/org-tab-dwim)
    (me/org-tab-dwim)
    (setq last-command 'me/org-tab-dwim)))

(defun org-cycle-test--press-signatures (n)
  "Press TAB N times; return the signature after each press."
  (let (sigs)
    (dotimes (_ n) (org-cycle-test--press) (push (org-cycle-test--signature) sigs))
    (nreverse sigs)))

(defmacro org-cycle-test--with-buffer (text &rest body)
  "Run BODY in a temp org buffer holding TEXT, point at its start."
  `(with-temp-buffer
     (insert ,text)
     (org-mode)
     (goto-char (point-min))
     (setq last-command nil org-cycle-subtree-status nil)
     ,@body))


(defun distinct-signature-sequence-p (first &rest rest)
  "Non-nil when each signature in FIRST REST... differs from its predecessor."
  (let ((prev first) (ok t))
    (dolist (sig rest) (when (equal sig prev) (setq ok nil)) (setq prev sig))
    ok))

;; --- flat subtrees: exactly two states ----------------------------------
(ert-deftest org-cycle-flat-list-item-toggles-two-states ()
  "The reported case: flat children of a list item, two presses to refold."
  (org-cycle-test--with-buffer
   "- [ ] Epic Quest:\n  - [ ] scan, file, and save\n  - [ ] take mbti quiz\n- [X] Code Journal\n"
   (let ((child (org-cycle-test--pos-of "scan"))
         (sigs (org-cycle-test--press-signatures 4)))
     ;; Every press changes what is visible: no no-op press.
     (should (apply #'distinct-signature-sequence-p (cons nil sigs)))
     ;; Exactly two distinct states across the whole cycle.
     (should (= 2 (length (delete-dups (copy-sequence (cons nil sigs))))))
     ;; Folded, shown, folded, shown.
     (should (equal (nth 0 sigs) (nth 2 sigs)))
     (should (equal (nth 1 sigs) (nth 3 sigs)))
     (should (nth 0 sigs))
     (should-not (nth 1 sigs))
     ;; The detection is real: in the folded state the child text is
     ;; invisible by char property and by org's own fold predicate.
     (org-cycle-test--press)          ; back to folded
     (should (get-char-property child 'invisible))
     (should (org-invisible-p child)))))


(ert-deftest org-cycle-flat-heading-toggles-two-states ()
  "A heading whose only child heading has nothing under it: two states."
  (org-cycle-test--with-buffer
   "* Head\n** Child\n* Next\n"
   (let ((sigs (org-cycle-test--press-signatures 4)))
     (should (apply #'distinct-signature-sequence-p (cons nil sigs)))
     (should (= 2 (length (delete-dups (copy-sequence (cons nil sigs))))))
     (should (equal (nth 0 sigs) (nth 2 sigs)))
     (should-not (nth 1 sigs)))))

;; --- deep subtrees: three states preserved ------------------------------
(ert-deftest org-cycle-deep-list-item-keeps-three-states ()
  "An item with a grandchild item visits folded, children, subtree."
  (org-cycle-test--with-buffer
   "- [ ] Epic Quest:\n  - [ ] scan\n    - [ ] scan detail\n  - [ ] take mbti quiz\n- [X] Code Journal\n"
   (let ((child (org-cycle-test--pos-of "scan"))
         (grandchild (org-cycle-test--pos-of "scan detail")))
     (org-cycle-test--press)          ; folded: everything below hidden
     (let ((folded (org-cycle-test--signature)))
       (should folded)
       (should (get-char-property child 'invisible))
       (org-cycle-test--press)        ; children: child shown, grandchild not
       (let ((children (org-cycle-test--signature)))
         (should children)
         (should-not (equal folded children))
         (should-not (get-char-property child 'invisible))
         (should (get-char-property grandchild 'invisible))
         (org-cycle-test--press)      ; subtree: everything visible
         (should-not (org-cycle-test--signature))
         (org-cycle-test--press)      ; folded again
         (should (equal folded (org-cycle-test--signature))))))))

(ert-deftest org-cycle-deep-heading-keeps-three-states ()
  "A heading whose child has body text visits all three states."
  (org-cycle-test--with-buffer
   "* Head\nbody\n** Child\nchild body\n* Next\n"
   (let ((child (org-cycle-test--pos-of "Child"))
         (child-body (org-cycle-test--pos-of "child body")))
     (org-cycle-test--press)
     (let ((folded (org-cycle-test--signature)))
       (should folded)
       (org-cycle-test--press)        ; children: child heading shown, its body not
       (let ((children (org-cycle-test--signature)))
         (should children)
         (should-not (equal folded children))
         (should-not (get-char-property child 'invisible))
         (should (get-char-property child-body 'invisible))
         (org-cycle-test--press)      ; subtree
         (should-not (org-cycle-test--signature))
         (org-cycle-test--press)
         (should (equal folded (org-cycle-test--signature))))))))

(ert-deftest org-cycle-flat-and-deep-under-both-fold-styles ()
  "The two/three-state behaviour holds for both org-fold core styles.
`org-fold-core-style' is `overlays' on Emacs 29+ and was
`text-properties' on the older pinned Emacs.app; `get-char-property'
reads the `invisible' property under both, which is what the
signature (and the skip check in org-setup.el) relies on."
  (dolist (style '(text-properties overlays))
    (let ((org-fold-core-style style))
      (org-cycle-test--with-buffer
       "- [ ] Epic Quest:\n  - [ ] scan\n  - [ ] take mbti quiz\n- [X] Code Journal\n"
       (let ((sigs (org-cycle-test--press-signatures 3)))
         (should (= 2 (length (delete-dups (copy-sequence (cons nil sigs)))))))))
    (let ((org-fold-core-style style))
      (org-cycle-test--with-buffer
       "- [ ] Epic Quest:\n  - [ ] scan\n    - [ ] scan detail\n- [X] Code Journal\n"
       (let ((sigs (org-cycle-test--press-signatures 3)))
         (should (= 3 (length (delete-dups (copy-sequence (cons nil sigs)))))))))))

;; --- other org-cycle behaviour is untouched -----------------------------
(ert-deftest org-cycle-shifttab-on-flat-heading-also-skips ()
  "S-TAB on a heading cycles that heading (normal state); flat = two states."
  (org-cycle-test--with-buffer
   "* Head\n** Child\n* Next\n"
   (let (sigs)
     (dotimes (_ 3)
       (setq this-command 'me/org-shifttab-dwim)
       (me/org-shifttab-dwim)
       (setq last-command 'me/org-shifttab-dwim)
       (push (org-cycle-test--signature) sigs))
     (setq sigs (nreverse sigs))
     (should (nth 0 sigs))
     (should-not (nth 1 sigs))
     (should (equal (nth 0 sigs) (nth 2 sigs))))))

(ert-deftest org-cycle-heading-body-only-still-toggles ()
  "No child headings: stock already skips CHILDREN; still two states."
  (org-cycle-test--with-buffer
   "* Head\nbody only\n* Next\n"
   (let ((sigs (org-cycle-test--press-signatures 3)))
     (should (nth 0 sigs))
     (should-not (nth 1 sigs))
     (should (equal (nth 0 sigs) (nth 2 sigs))))))

(ert-deftest org-cycle-heading-no-children-does-nothing ()
  "An empty heading has nothing to fold: no error, nothing hidden."
  (org-cycle-test--with-buffer
   "* Head\n"
   (org-cycle-test--press)
   (org-cycle-test--press)
   (should-not (org-cycle-test--signature))
   (should (equal (buffer-string) "* Head\n"))))

(ert-deftest org-cycle-at-table-moves-to-next-field ()
  "TAB in a table is field motion, not fold cycling."
  (org-cycle-test--with-buffer
   "* Head\n| a | b |\n| c | d |\n"
   (goto-char (+ 2 (org-cycle-test--pos-of "| a |")))
   (org-cycle-test--press)
   (should (equal (buffer-string) "* Head\n| a | b |\n| c | d |\n"))
   (should-not (org-cycle-test--signature))
   ;; Point is in the next field (on/after the `b' cell's start).
   (should (>= (point) (org-cycle-test--pos-of "b")))))

(ert-deftest org-cycle-prefix-arg-global-cycling-still-works ()
  "C-u TAB cycles the whole buffer (overview -> contents), not a subtree."
  (org-cycle-test--with-buffer
   "* A\n** B\nb body\n* C\nc body\n"
   (org-cycle-test--press '(4))
   (let ((overview (org-cycle-test--signature)))
     (should overview)                ; B and both bodies hidden
     (should (get-char-property (org-cycle-test--pos-of "B") 'invisible))
     (org-cycle-test--press '(4))
     (let ((contents (org-cycle-test--signature)))
       (should-not (equal overview contents))
       ;; Contents: headings visible, bodies still hidden.
       (should-not (get-char-property (org-cycle-test--pos-of "B") 'invisible))
       (should (get-char-property (org-cycle-test--pos-of "b body") 'invisible))))))

;;; org-cycle-test.el ends here
