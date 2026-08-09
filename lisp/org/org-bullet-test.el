;;; org-bullet-test.el --- regression harness for org bullet continuation -*- lexical-binding: t; -*-
;;;
;;; Exercises the REAL functions in org-setup.el (s-RET / s-S-RET / plain RET
;;; list-continuation) against a table of buffer scenarios.  Run:
;;;
;;;   emacs --batch -L lisp -L lisp/org -l lisp/org/org-bullet-test.el
;;;
;;; The harness loads org-setup.el in batch by providing the elpaca-managed
;;; packages it requires (org-re-reveal) and stubbing `meow-insert' (which only
;;; switches meow states).  org-present-cloud pulls in api-key, both of which
;;; live under lisp/ -- hence `-L lisp'.

(require 'ert)

;; --- stand up the real org-setup.el in batch ---------------------------
(require 'org)
(require 'org-list)
(require 'org-element)
(provide 'org-re-reveal)            ; not present under elpaca in batch
(require 'org-setup)

;; Match the production custom value so heading insertion has no blank line.
(setq org-blank-before-new-entry '((heading . nil) (plain-list-item . nil)))

;; `meow-insert' only flips meow state; stub it so point stays put.
(defun meow-insert () )

;; --- runner -------------------------------------------------------------
(defvar me/bullet--failures 0
  "Count of failing cases in the current run.")

(defun me/bullet--run (label command input expected)
  "Run COMMAND on a temp org buffer built from INPUT and assert EXPECTED.
INPUT contains a literal `|' marking where point starts (it is deleted
before COMMAND runs).  Prints PASS/FAIL and tallies `me/bullet--failures'."
  (with-temp-buffer
    (insert input)
    (org-mode)
    (goto-char (point-min))
    (let ((m (search-forward "|" nil t)))
      (unless m (user-error "no `|' sentinel in input for %s" label))
      (delete-char -1))               ; drop the sentinel; point now where it was
    (funcall command)
    (let ((got (buffer-substring-no-properties (point-min) (point-max)))
          (pt  (point)))
      (if (equal got expected)
          (princ (format "PASS  %s\n" label))
        (setq me/bullet--failures (1+ me/bullet--failures))
        (princ (format "FAIL  %s\n      input:    %S\n      expected: %S\n      got:      %S\n      point:    %d\n"
                       label input expected got pt))))))

(defun me/bullet--run-point (label command input expected-point-after)
  "Like `me/bullet--run' but also assert the char before point.
EXPECTED-POINT-AFTER is the character that should immediately precede
point (e.g. ?\\s for `right after the bullet prefix')."
  (with-temp-buffer
    (insert input)
    (org-mode)
    (goto-char (point-min))
    (search-forward "|")
    (delete-char -1)
    (funcall command)
    (let ((before (char-before (point))))
      (if (eq before expected-point-after)
          (princ (format "PASS  %s (point)\n" label))
        (setq me/bullet--failures (1+ me/bullet--failures))
        (princ (format "FAIL  %s (point): char-before=%S, want %S\n"
                       label before expected-point-after))))))

(defmacro me/bullet--below () '#'me/org-insert-bullet-below)
(defmacro me/bullet--above () '#'me/org-insert-bullet-above)
(defmacro me/bullet--ret   () '#'org-return)

(defun me/bullet--test-all ()
  "Run every bullet-continuation case and report."
  (setq me/bullet--failures 0)
  (let ((run (symbol-function #'me/bullet--run)))
    ;; ===================== s-RET (below) ============================
    ;; plain-list items
    (funcall run "below: dash item EOL"        (me/bullet--below) "- foo|"            "- foo\n- ")
    (funcall run "below: dash item midline"    (me/bullet--below) "- fo|o"            "- foo\n- ")
    (funcall run "below: plus item EOL"        (me/bullet--below) "+ foo|"            "+ foo\n+ ")
    (funcall run "below: indented star EOL"    (me/bullet--below) "  * foo|"          "  * foo\n  * ")
    (funcall run "below: numbered EOL"         (me/bullet--below) "1. foo|"           "1. foo\n2. ")
    (funcall run "below: checkbox [ ] EOL"     (me/bullet--below) "- [ ] foo|"        "- [ ] foo\n- [ ] ")
    (funcall run "below: checkbox [X] EOL"     (me/bullet--below) "- [X] foo|"        "- [X] foo\n- [ ] ")
    ;; headlines
    (funcall run "below: h1 EOL"               (me/bullet--below) "* head|"           "* head\n* ")
    (funcall run "below: h2 EOL"               (me/bullet--below) "** head|"          "** head\n** ")
    (funcall run "below: h3 EOL"               (me/bullet--below) "*** head|"         "*** head\n*** ")
    (funcall run "below: h2 TODO EOL"          (me/bullet--below) "** TODO head|"     "** TODO head\n** ")
    (funcall run "below: h2 midline"           (me/bullet--below) "** hea|d"          "** head\n** ")
    (funcall run "below: h2 BOL inserts below" (me/bullet--below) "|** head"          "** head\n** ")
    ;; blank lines
    (funcall run "below: blank under dash"     (me/bullet--below) "- foo\n|"          "- foo\n- ")
    (funcall run "below: whitespace under h2"  (me/bullet--below) "** head\n   |"     "** head\n** ")
    (funcall run "below: blank after prose h2" (me/bullet--below) "** head\nbody\n|"  "** head\nbody\n** ")
    ;; plain text (the fix)
    (funcall run "below: prose under h2 -> h2" (me/bullet--below) "** head\nbody|"    "** head\nbody\n** ")
    (funcall run "below: prose under h1 -> h1" (me/bullet--below) "* head\nbody|"     "* head\nbody\n* ")
    (funcall run "below: prose under h2, 2 lines" (me/bullet--below)
             "** TODO message John Russell new dl dates\nonce you receive them\non fb Messenger|"
             "** TODO message John Russell new dl dates\nonce you receive them\non fb Messenger\n** ")
    (funcall run "below: item continuation -> item" (me/bullet--below) "- item\n  detail|"   "- item\n  detail\n- ")
    (funcall run "below: indented item cont"   (me/bullet--below) "  - item\n    detail|" "  - item\n    detail\n  - ")
    (funcall run "below: checkbox item cont"   (me/bullet--below) "- [ ] a\n  more|"  "- [ ] a\n  more\n- [ ] ")
    (funcall run "below: top-of-file prose -> dash" (me/bullet--below) "just text|"   "just text\n- ")
    (funcall run "below: prose under nested h3" (me/bullet--below)
             "** parent\n*** child\nsome body|" "** parent\n*** child\nsome body\n*** ")

    ;; ===================== s-S-RET (above) ==========================
    (funcall run "above: dash item EOL"        (me/bullet--above) "- foo|"            "- \n- foo")
    (funcall run "above: plus item EOL"        (me/bullet--above) "+ foo|"            "+ \n+ foo")
    (funcall run "above: indented star EOL"    (me/bullet--above) "  * foo|"          "  * \n  * foo")
    (funcall run "above: numbered EOL renum"   (me/bullet--above) "1. foo|"           "1. \n2. foo")
    (funcall run "above: checkbox [X] EOL"     (me/bullet--above) "- [X] foo|"        "- [ ] \n- [X] foo")
    (funcall run "above: h2 EOL"               (me/bullet--above) "** head|"          "** \n** head")
    (funcall run "above: h2 TODO EOL"          (me/bullet--above) "** TODO head|"     "** \n** TODO head")
    (funcall run "above: h2 BOL inserts above" (me/bullet--above) "|** head"          "** \n** head")
    (funcall run "above: blank under dash"     (me/bullet--above) "- foo\n|"          "- foo\n- ")
    (funcall run "above: blank after prose h2" (me/bullet--above) "** head\nbody\n|"  "** head\nbody\n** ")
    (funcall run "above: prose under h2 -> h2" (me/bullet--above) "** head\nbody|"    "** head\n** \nbody")
    (funcall run "above: top-of-file prose"    (me/bullet--above) "just text|"        "- \njust text")

    ;; ===================== plain RET (advice) =======================
    (funcall run "RET: continue dash item"     (me/bullet--ret)   "- foo|"            "- foo\n- ")
    (funcall run "RET: heading just newline"   (me/bullet--ret)   "** head|"          "** head\n")
    (funcall run "RET: empty item exit top"    (me/bullet--ret)   "- |"               "")

    ;; ===================== point-after checks =======================
    (me/bullet--run-point "point: bug case after prefix" (me/bullet--below)
                          "** head\nbody|" ?\s)
    (me/bullet--run-point "point: dash item after prefix" (me/bullet--below)
                          "- foo|" ?\s))
  (princ (format "\n==== %d failure(s) ====\n" me/bullet--failures))
  (kill-emacs (if (zerop me/bullet--failures) 0 1)))

(me/bullet--test-all)
