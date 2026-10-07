;;; org-bullet-test.el --- regression harness for org bullet continuation -*- lexical-binding: t; -*-
;;;
;;; Exercises the REAL functions in org-setup.el against a table of buffer
;;; scenarios.  The bullet model is now split by key chord:
;;;
;;;   s-RET   / s-S-RET   (Cmd-Enter / Cmd-Shift-Enter)  -> ALWAYS a `*'
;;;                                                         headline (below/above)
;;;   M-RET   / M-S-RET   (Opt-Return / Opt-Shift-Return) -> ALWAYS a `- '
;;;                                                          dash item (below/above)
;;;   plain RET                                     -> continue the current list
;;;   meow `D' (open-below)                         -> continue the current list
;;;   S-TAB (<backtab>, insert state)               -> outdent item one level
;;;   SPC m f / SPC m u                              -> fold / unfold whole file
;;;
;;; Run:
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

;; `me/org--insert-state-p' gates the S-TAB / TAB structural branches in
;; `me/org-shifttab-dwim' / `me/org-tab-dwim'.  The stab tests below drive
;; the INSERT-state outdent branch, so make the state a toggle.  (Only
;; defined when meow itself is absent, as in batch -- defadvice-free.)
(defvar me/bullet--insert-state nil)
(unless (fboundp 'meow-insert-mode-p)
  (defun meow-insert-mode-p () me/bullet--insert-state))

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

(defmacro me/bullet--h-below () '#'me/org-insert-headline-below)

(defun me/bullet--run-folded (label command input fold-regex expected)
  "Run COMMAND on a temp org buffer built from INPUT with headings
matching FOLD-REGEX folded, under BOTH org fold styles
\='text-properties and \='overlays.  INPUT carries a literal \='|' point
sentinel (deleted after folding, before COMMAND runs).  Asserts the
buffer reaches EXPECTED after one simulated keypress, that the
keypress is not eaten by `org-catch-invisible-edits' (the folded-
heading bug: the inserted line lands in the fold, first key errors
\='Edit in invisible region aborted\='), and that the folded body stays
folded.  Prints PASS/FAIL per style and tallies failures."
  (dolist (style '(text-properties overlays))
    (let ((org-fold-core-style style))
      (with-temp-buffer
        (insert input)
        (org-mode)
        (save-excursion
          (goto-char (point-min))
          (while (re-search-forward org-heading-regexp nil t)
            (goto-char (match-beginning 0))
            (when (looking-at-p fold-regex) (org-fold-subtree t))
            (end-of-line)))
        (goto-char (point-min))
        (search-forward "|")
        (delete-char -1)
        (let ((problems nil))
          (condition-case err
              (funcall command)
            (error (push (format "command error: %s" (error-message-string err))
                         problems)))
          ;; The inserted line (point's line) must be visible: neither
          ;; the char before point nor the one at point may be hidden.
          (when (or (get-char-property (point) 'invisible)
                    (get-char-property (max (point-min) (1- (point))) 'invisible))
            (push "inserted line is invisible" problems))
          ;; First keypress: exactly what self-insert runs via org's
          ;; advice -- must not error, must land.
          (condition-case err
              (progn
                (org-fold-check-before-invisible-edit 'insert-before)
                (insert "X"))
            (error (push (format "first key: %s" (error-message-string err))
                         problems)))
          ;; The folded subtree must stay folded.
          (let ((body-pos (save-excursion
                            (goto-char (point-min))
                            (and (search-forward "body" nil t) (1- (point))))))
            (when (and body-pos
                       (not (org-fold-folded-p body-pos 'headline)))
              (push "folded subtree was unfolded" problems)))
          (let ((got (buffer-substring-no-properties (point-min) (point-max))))
            (unless (equal got expected)
              (push (format "content: got %S want %S" got expected) problems)))
          (if problems
              (progn
                (setq me/bullet--failures (+ me/bullet--failures 1))
                (princ (format "FAIL  %s [%s]\n      %s\n" label style
                               (mapconcat #'identity problems "; "))))
            (princ (format "PASS  %s [%s]\n" label style))))))))
(defmacro me/bullet--h-above () '#'me/org-insert-headline-above)
(defmacro me/bullet--d-below () '#'me/org-insert-dash-below)
(defmacro me/bullet--d-above () '#'me/org-insert-dash-above)
(defmacro me/bullet--ret    () '#'org-return)
(defmacro me/bullet--stab   ()
  "Call the S-TAB entry point (`me/org-shifttab-dwim') in insert state,
where its item-outdent branch lives."
  `(lambda ()
     (let ((me/bullet--insert-state t))
       (me/org-shifttab-dwim))))

(defun me/bullet--test-all ()
  "Run every bullet-continuation case and report."
  (setq me/bullet--failures 0)
  (let ((run (symbol-function #'me/bullet--run))
        (run-folded (symbol-function #'me/bullet--run-folded)))
    ;; ===================== s-RET (headline below) ==================
    ;; ALWAYS a `*' headline, never a list bullet.  Level matches the
    ;; enclosing heading (top-level -> level 1).  Current line is never split.
    (funcall run "h-below: h1 EOL"            (me/bullet--h-below) "* head|"           "* head\n* ")
    (funcall run "h-below: h2 EOL"            (me/bullet--h-below) "** head|"          "** head\n** ")
    (funcall run "h-below: h3 EOL"            (me/bullet--h-below) "*** head|"         "*** head\n*** ")
    (funcall run "h-below: h2 midline"        (me/bullet--h-below) "** hea|d"          "** head\n** ")
    (funcall run "h-below: h2 TODO EOL"       (me/bullet--h-below) "** TODO head|"     "** TODO head\n** ")
    (funcall run "h-below: h2 then sibling"   (me/bullet--h-below) "* one\n** two|"    "* one\n** two\n** ")
    (funcall run "h-below: dash item -> h1"   (me/bullet--h-below) "- foo|"            "- foo\n* ")
    (funcall run "h-below: dash item under h2"(me/bullet--h-below) "** head\n- foo|"   "** head\n- foo\n** ")
    (funcall run "h-below: plus item -> h1"   (me/bullet--h-below) "+ foo|"            "+ foo\n* ")
    (funcall run "h-below: numbered -> h1"    (me/bullet--h-below) "1. foo|"           "1. foo\n* ")
    (funcall run "h-below: checkbox -> h1"    (me/bullet--h-below) "- [ ] foo|"        "- [ ] foo\n* ")
    (funcall run "h-below: indented star -> h1" (me/bullet--h-below) "  * foo|"        "  * foo\n* ")
    (funcall run "h-below: prose under h2 -> h2" (me/bullet--h-below) "** head\nbody|" "** head\nbody\n** ")
    (funcall run "h-below: prose under h1 -> h1" (me/bullet--h-below) "* head\nbody|"  "* head\nbody\n* ")
    (funcall run "h-below: prose top-of-file -> h1" (me/bullet--h-below) "just text|"  "just text\n* ")
    (funcall run "h-below: blank under h2"    (me/bullet--h-below) "** head\n|"        "** head\n** ")
    (funcall run "h-below: blank top-of-file" (me/bullet--h-below) "|"                 "* ")

    ;; ===================== s-S-RET (headline above) ================
    (funcall run "h-above: h2 EOL"            (me/bullet--h-above) "** head|"          "** \n** head")
    (funcall run "h-above: h2 BOL"            (me/bullet--h-above) "|** head"          "** \n** head")
    (funcall run "h-above: h1 EOL"            (me/bullet--h-above) "* head|"           "* \n* head")
    (funcall run "h-above: dash under h2"     (me/bullet--h-above) "** head\n- foo|"   "** head\n** \n- foo")
    (funcall run "h-above: numbered under h2" (me/bullet--h-above) "** head\n1. foo|"  "** head\n** \n1. foo")
    (funcall run "h-above: prose under h2"    (me/bullet--h-above) "** head\nbody|"    "** head\n** \nbody")
    (funcall run "h-above: dash top-level -> h1" (me/bullet--h-above) "- foo|"        "* \n- foo")
    (funcall run "h-above: prose top-of-file -> h1" (me/bullet--h-above) "just text|" "* \njust text")
    (funcall run "h-above: blank under h2"    (me/bullet--h-above) "** head\n|"        "** head\n** ")

    ;; ===================== M-RET (dash below) ======================
    ;; Dash below: never a headline, never `+', never numbered.  On a
    ;; checkbox item the new bullet MATCHES that kind (`- [ ] ', freshly
    ;; unchecked); otherwise a plain `- '.  Indentation of the current
    ;; line is copied so nested lists stay nested.
    (funcall run "d-below: h1 -> dash"        (me/bullet--d-below) "* head|"           "* head\n- ")
    (funcall run "d-below: h2 -> dash"        (me/bullet--d-below) "** head|"          "** head\n- ")
    (funcall run "d-below: dash item EOL"     (me/bullet--d-below) "- foo|"            "- foo\n- ")
    (funcall run "d-below: plus -> dash"      (me/bullet--d-below) "+ foo|"            "+ foo\n- ")
    (funcall run "d-below: numbered -> dash"  (me/bullet--d-below) "1. foo|"           "1. foo\n- ")
    (funcall run "d-below: checkbox -> dash"  (me/bullet--d-below) "- [ ] foo|"        "- [ ] foo\n- [ ] ")
    (funcall run "d-below: checkbox [X] -> dash" (me/bullet--d-below) "- [X] foo|"    "- [X] foo\n- [ ] ")
    (funcall run "d-below: indented dash"     (me/bullet--d-below) "  - bar|"          "  - bar\n  - ")
    (funcall run "d-below: prose under h2"    (me/bullet--d-below) "** head\nbody|"    "** head\nbody\n- ")
    (funcall run "d-below: prose top-of-file" (me/bullet--d-below) "just text|"        "just text\n- ")
    (funcall run "d-below: blank under h2"    (me/bullet--d-below) "** head\n|"        "** head\n- ")

    ;; ===================== M-S-RET (dash above) ====================
    (funcall run "d-above: dash item EOL"     (me/bullet--d-above) "- foo|"            "- \n- foo")
    (funcall run "d-above: h2 -> dash"        (me/bullet--d-above) "** head|"          "- \n** head")
    (funcall run "d-above: prose under h2"    (me/bullet--d-above) "** head\nbody|"    "** head\n- \nbody")
    (funcall run "d-above: prose top-of-file" (me/bullet--d-above) "just text|"        "- \njust text")
    (funcall run "d-above: indented dash"     (me/bullet--d-above) "  - bar|"          "  - \n  - bar")

    ;; ===================== plain RET (advice) ======================
    ;; Plain RET: mid-line the item SPLITS at point (tail moves onto a new
    ;; matching item below); at EOL it continues the list (matching kind).
    (funcall run "RET: continue dash item"    (me/bullet--ret)   "- foo|"              "- foo\n- ")
    (funcall run "RET: midline split carries tail" (me/bullet--ret)
             "- measure size |weight (maybe take home for this)"
             "- measure size\n- weight (maybe take home for this)")
    (funcall run "RET: midline split in list" (me/bullet--ret)
             "- get pictures\n- measure size |weight\n- "
             "- get pictures\n- measure size\n- weight\n- ")
    (funcall run "RET: midline split checkbox" (me/bullet--ret)
             "- [ ] measure |weight"            "- [ ] measure\n- [ ] weight")
    (funcall run "RET: midline split numbered enumerates" (me/bullet--ret)
             "1. one |tail\n2. two"             "1. one\n2. tail\n3. two")
    (funcall run "RET: midline split keeps indent" (me/bullet--ret)
             "- a\n  - b |tail"                 "- a\n  - b\n  - tail")
    ;; Point in the bullet region (text after): empty item lands above the
    ;; tail -- textually a split at that position, NOT an item below.
    (funcall run "RET: right after bullet" (me/bullet--ret)
             "- |foo"                           "- \n- foo")
    (funcall run "RET: heading just newline"  (me/bullet--ret)   "** head|"            "** head\n")
    (funcall run "RET: empty item exit top"   (me/bullet--ret)   "- |"                 "")
    ;; Empty item at the outermost level: strip the bullet, KEEP the line
    ;; (a blank separator).  Deleting through the newline would pull the
    ;; following line up.
    (funcall run "RET: empty item keeps below" (me/bullet--ret)  "- foo\n- |\nbar"     "- foo\n\nbar")
    (funcall run "RET: empty checkbox keeps below" (me/bullet--ret)
             "- [ ] foo\n- [ ] |\nbar" "- [ ] foo\n\nbar")
    (funcall run "RET: empty checkbox keeps next item" (me/bullet--ret)
             "- [ ] foo\n- [ ] |\n- [ ] next" "- [ ] foo\n\n- [ ] next")
    ;; Two RETs on a checkbox item: first continues the list, second
    ;; exits it by turning the empty continuation into a blank line.
    (funcall run "RET: checkbox twice -> blank below"
             (lambda () (org-return) (org-return))
             "- [ ] foo|\nbar" "- [ ] foo\n\nbar")
    (funcall run "RET: checkbox twice last line"
             (lambda () (org-return) (org-return))
             "- [ ] foo|" "- [ ] foo\n")
    ;; Cursor at/before the bullet: plain RET just splits the line there
    ;; (pushes the item down) -- it does NOT continue the list.
    (funcall run "RET: BOL before bullet"     (me/bullet--ret)   "|- foo"              "\n- foo")
    (funcall run "RET: on bullet char"        (me/bullet--ret)   "|-foo"               "\n-foo")
    (funcall run "RET: in indent before bullet" (me/bullet--ret) "  |- foo"            "  \n- foo")

    ;; ===================== S-TAB (outdent item) ====================
    ;; Outdents ONE level per press; children and body move with the
    ;; item; at the outermost level the press is a no-op.
    (funcall run "stab: nested item outdents" (me/bullet--stab)
             "- a\n  - b|"                     "- a\n- b")
    (funcall run "stab: two presses walk to col 0"
             (me/bullet--stab)
             "- a\n    - b|"                   "- a\n- b")
    (funcall run "stab: top-level no-op" (me/bullet--stab)
             "- b|"                          "- b")
    (funcall run "stab: children move too" (me/bullet--stab)
             "- a\n  - b|\n    - c"           "- a\n- b\n  - c")
    (funcall run "stab: body moves too" (me/bullet--stab)
             "- a\n  - b|\n    cont"          "- a\n- b\n  cont")
    (funcall run "stab: checkbox outdents" (me/bullet--stab)
             "- a\n  - [ ] b|"                "- a\n- [ ] b")
    ;; A numbered item outdenting into a dash list takes the list's
    ;; bullet (stock org homogenization, same as S-M-<left>).
    (funcall run "stab: numbered outdents" (me/bullet--stab)
             "- a\n  1. b|"                   "- a\n- b")
    ;; Off an item: falls back to `org-shifttab' visibility cycling,
    ;; which never changes buffer contents.
    (funcall run "stab: off item cycles only" (me/bullet--stab)
             "plain text|"                   "plain text")

    ;; ===================== point-after checks ======================
    (me/bullet--run-point "point: headline-below after prefix" (me/bullet--h-below)
                          "** head|" ?\s)
    (me/bullet--run-point "point: dash-below after prefix" (me/bullet--d-below)
                          "- foo|" ?\s)
    ;; Mid-line split leaves point right after the new bullet, before
    ;; the carried-over tail (char-before = the bullet's space).
    (me/bullet--run-point "point: midline split before tail" (me/bullet--ret)
                          "- measure size |weight" ?\s)

    ;; ============ folded-subtree cases (both fold styles) ==========
    ;; Regression for the invisible-edit bug: s-RET on a FOLDED heading
    ;; whose subtree runs to the end of the buffer used to re-fold the
    ;; inserted stars (text-properties style) or swallow them in the
    ;; fold overlay (overlays style), leaving the new heading shown as
    ;; a bare `...' and eating the first keypress with
    ;; `org-catch-invisible-edits'.  `X' in the expected strings is the
    ;; simulated first keypress.
    (funcall run-folded "fold: h-below on folded h1 at EOB"
             (me/bullet--h-below) "* h1|\nbody\n" "\\* h1" "* h1\nbody\n* X\n")
    (funcall run-folded "fold: h-below on folded h1 with child at EOB"
             (me/bullet--h-below) "* h1|\nbody\n** sub\nsubbody\n" "\\* h1"
             "* h1\nbody\n** sub\nsubbody\n* X\n")
    (funcall run-folded "fold: h-below on folded h1 mid-buffer"
             (me/bullet--h-below) "* h1|\nbody\n* h2\nbody2\n" "\\* h1"
             "* h1\nbody\n* X\n* h2\nbody2\n")
    (funcall run-folded "fold: d-below on folded h1 title"
             (me/bullet--d-below) "* h1|\nbody\n" "\\* h1" "* h1\n- X\nbody\n")

    ;; ===================== fold-all (SPC m f) =====================
    ;; `me/org-fold-all' collapses the whole buffer to top-level
    ;; headings regardless of point, and is DETERMINISTIC (repeat
    ;; presses stay folded, unlike S-TAB global cycling).  The SPC m f
    ;; leader binding lives in keybinds.el; this exercises the command.
    (let ((pass t))
      (with-temp-buffer
                  (insert "* one\nbody\n** sub\ndeep body\n*** subsub\nlast\n")
                  (org-mode)
                  (goto-char 23)          ; point deep in the level-3 subtree
                  (me/org-fold-all)
                  (let ((vis (lambda (p) (not (org-invisible-p p)))))
                    (setq pass (and pass
                                    (funcall vis 3)     ; level-1 heading shown
                                    (not (funcall vis 7))   ; everything else folded
                                    (not (funcall vis 15))
                                    (not (funcall vis 23))
                                    (not (funcall vis 35))
                                    (not (funcall vis 42))))
                    ;; repeat presses stay folded
                    (me/org-fold-all)
                    (setq pass (and pass (org-invisible-p 15)))))
      (if pass
          (princ "PASS  fold-all: deep point folds whole file, repeat stays folded\n")
        (setq me/bullet--failures (1+ me/bullet--failures))
        (princ "FAIL  fold-all: deep point folds whole file, repeat stays folded\n")))
    ;; SPC m u mirror: unfold restores everything (incl. a drawer)
    (let ((pass t))
      (with-temp-buffer
        (insert "* one\nbody\n** sub\ndeep body\n*** subsub\nlast\n")
        (org-mode)
        (goto-char 23)
        (me/org-fold-all)
        (me/org-unfold-all)
        (let ((vis (lambda (p) (not (org-invisible-p p)))))
          (setq pass (and pass
                          (funcall vis 3) (funcall vis 7)
                          (funcall vis 15) (funcall vis 23)
                          (funcall vis 35) (funcall vis 42)))))
      (if pass
          (princ "PASS  unfold-all: restores everything fold-all hid\n")
        (setq me/bullet--failures (1+ me/bullet--failures))
        (princ "FAIL  unfold-all: restores everything fold-all hid\n"))))
  (princ (format "\n==== %d failure(s) ====\n" me/bullet--failures))
  (kill-emacs (if (zerop me/bullet--failures) 0 1)))

(me/bullet--test-all)
