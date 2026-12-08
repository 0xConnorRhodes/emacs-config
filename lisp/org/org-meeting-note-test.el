;;; org-meeting-note-test.el --- ERT tests for meeting note creation stamps -*- lexical-binding: t; -*-
;;;
;;; Exercises `me/meeting-note--stamp' and `me/new-meeting-note--create'
;;; in org-setup.el: a newly created meeting note carries its creation
;;; stamp (meeting name, meeting date, creation instant) in its
;;; content, and an existing file is visited unchanged, stamp or not.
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
  "Stamp lines carry NAME, the date from TIME, and the CREATED instant."
  (let* ((time (encode-time 0 0 9 8 12 2026 -21600))
         (created (encode-time 0 31 14 7 12 2026 -21600))
         (stamp (me/meeting-note--stamp "Example Person 1on1" time created)))
    (should (string-prefix-p "#+meeting_name: Example Person 1on1\n" stamp))
    (should (string-match-p "^#\\+meeting_date: 2026-12-08$" stamp))
    (should (string-match-p
             "^#\\+created_at: 2026-12-07T14:31:00-06:00$" stamp))
    (should (string-suffix-p "\n\n" stamp))))

(ert-deftest me/new-meeting-note--create-stamps-new-file ()
  "A new meeting note file is created holding its stamp."
  (let* ((time (encode-time 0 0 11 8 12 2026))
         (path (expand-file-name "mt/261208-example-person-1on1.org"
                                 me/notes-dir)))
    (me/new-meeting-note--create "Example Person 1on1" time)
    (should (file-exists-p path))
    (let ((content (with-temp-buffer
                     (insert-file-contents path)
                     (buffer-string))))
      (should (string-prefix-p "#+meeting_name: Example Person 1on1\n"
                               content))
      (should (string-match-p "^#\\+meeting_date: 2026-12-08$" content))
      (should (string-match-p
               "^#\\+created_at: [0-9-]+T[0-9:]+\\(Z\\|[+-][0-9:]+\\)$"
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
