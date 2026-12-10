;;; org-meeting-note-test.el --- ERT tests for meeting note creation stamps -*- lexical-binding: t; -*-
;;;
;;; Exercises `me/meeting-note--stamp' and `me/new-meeting-note--create'
;;; in org-setup.el: a newly created meeting note carries its creation
;;; stamp (the creation instant only) in its content and opens with
;;; point after the stamp's blank line, and an existing file is
;;; visited unchanged, stamp or not.
;;;
;;; Run from the emacs-config root:
;;;
;;;   emacs --batch -L lisp -L lisp/org -l lisp/org/org-meeting-note-test.el \
;;;     -f ert-run-tests-batch-and-exit

(require 'ert)

;; Keep the agenda file walk in org-setup's :config out of any real
;; notes vault (it walks $NOTES_DIR recursively at load).
(setenv "NOTES_DIR" (make-temp-file "org-meeting-note-test-notes" t))
(require 'org)
(provide 'org-re-reveal)            ; not present under elpaca in batch
(require 'org-setup)
(unless (fboundp 'meow-insert)
  (defun meow-insert () ))
(unless (fboundp 'meow-insert-mode-p)
  (defun meow-insert-mode-p () nil))

(ert-deftest me/meeting-note--stamp-format ()
  "The stamp is the CREATED instant only: no name, no meeting date."
  (let* ((created (encode-time 0 31 14 7 12 2026 -21600))
         (stamp (me/meeting-note--stamp created)))
    (should (string= stamp "#+created_at: 2026-12-07T14:31:00-06:00\n\n"))))

(ert-deftest me/new-meeting-note--create-stamps-new-file ()
  "A new meeting note file is created holding only its creation stamp.
The visited buffer is left with point at the end of the buffer, the
line after the stamp's blank line."
  (let* ((time (encode-time 0 0 11 8 12 2026))
         (path (expand-file-name "mt/261208-example-person-1on1.org"
                                 me/notes-dir)))
    (me/new-meeting-note--create "Example Person 1on1" time)
    (should (file-exists-p path))
    (should (= (point) (point-max)))
    (let ((content (with-temp-buffer
                     (insert-file-contents path)
                     (buffer-string))))
      (should (string-prefix-p "#+created_at: " content))
      (should (string-match-p
               "^#\\+created_at: [0-9-]+T[0-9:]+\\(Z\\|[+-][0-9:]+\\)$"
               content))
      (should (string-suffix-p "\n\n" content))
      (should-not (string-match-p "#\\+meeting_name:\\|#\\+meeting_date:"
                                  content)))
    (kill-buffer (get-file-buffer path))))

(ert-deftest me/new-meeting-note--create-leaves-existing-file ()
  "An existing meeting note is visited unchanged: no stamp is added."
  (let* ((time (encode-time 0 0 11 8 12 2026))
         (dir (expand-file-name "mt" me/notes-dir))
         (path (expand-file-name "261208-example-existing-meeting.org" dir)))
    (make-directory dir t)
    (with-temp-file path (insert "* already here\n"))
    (me/new-meeting-note--create "Example Existing Meeting" time)
    (should (equal (with-temp-buffer
                     (insert-file-contents path)
                     (buffer-string))
                   "* already here\n"))
    (kill-buffer (get-file-buffer path))))

;;; org-meeting-note-test.el ends here
