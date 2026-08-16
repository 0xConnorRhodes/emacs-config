;;; terminal-test.el --- ERT tests for ghostel sudo password memory -*- lexical-binding: t; -*-
;;;
;;; Exercises the helpers in terminal.el without loading ghostel
;;; (`use-package' is stubbed so the ghostel :config block is skipped).
;;;
;;; Run from the repo:
;;;   emacs --batch -L configs/emacs/lisp -l configs/emacs/lisp/terminal-test.el \
;;;     -f ert-run-tests-batch-and-exit

(require 'ert)
(require 'use-package)
(require 'auth-source)

;; Skip the live ghostel use-package form; we only need the sudo helpers.
(defmacro use-package (&rest _) nil)
(defvar meow-mode-state-list nil)
(require 'terminal)

(defmacro terminal-test-with-authinfo (&rest body)
  "Run BODY with `me/ghostel-sudo-authinfo-file' bound to a temp file."
  `(let* ((me/ghostel-sudo-authinfo-file (make-temp-file "ghostel-sudo-authinfo-"))
          (auth-sources (list me/ghostel-sudo-authinfo-file))
          (default-directory (expand-file-name "~/")))
     (unwind-protect
         (progn ,@body)
       (when (file-exists-p me/ghostel-sudo-authinfo-file)
         (delete-file me/ghostel-sudo-authinfo-file)))))

(ert-deftest terminal-sudo-auth-host-is-localhost-when-local ()
  (let ((default-directory (expand-file-name "~/")))
    (should (equal (me/ghostel--sudo-auth-host) "localhost"))))

(ert-deftest terminal-sudo-auth-user-from-linux-prompt ()
  (should (equal (me/ghostel--sudo-auth-user
                  "[sudo] password for alice:")
                 "alice")))

(ert-deftest terminal-sudo-auth-user-falls-back-to-login ()
  (should (equal (me/ghostel--sudo-auth-user "Password:")
                 (user-login-name))))

(ert-deftest terminal-sudo-prompt-p-linux-row ()
  (should (me/ghostel--sudo-prompt-p "[sudo] password for connor:")))

(ert-deftest terminal-sudo-prompt-p-macos-via-recent-sudo ()
  (with-temp-buffer
    (insert "~/code/example % sudo brew install foo\nPassword:")
    (should (me/ghostel--sudo-prompt-p "Password:"))))

(ert-deftest terminal-sudo-prompt-p-rejects-ssh ()
  (with-temp-buffer
    (insert "~/code/example % ssh host\nuser@host's password:")
    (should-not (me/ghostel--sudo-prompt-p "user@host's password:"))))

(ert-deftest terminal-netrc-quote-plain ()
  (should (equal (me/ghostel--netrc-quote "abc123") "abc123")))

(ert-deftest terminal-netrc-quote-space-and-hash ()
  (should (equal (me/ghostel--netrc-quote "s3cret!# x")
                 "\"s3cret!# x\"")))

(ert-deftest terminal-sudo-password-save-and-lookup ()
  (terminal-test-with-authinfo
   (me/ghostel--sudo-password-save "Password:" "s3cret!# x")
   (should (equal (me/ghostel--sudo-password-lookup "Password:")
                  "s3cret!# x"))
   (should (equal (file-modes me/ghostel-sudo-authinfo-file) #o600))))

(ert-deftest terminal-sudo-password-save-replaces-stale ()
  (terminal-test-with-authinfo
   (me/ghostel--sudo-password-save "Password:" "oldpass")
   (me/ghostel--sudo-password-save "Password:" "newpass")
   (should (equal (me/ghostel--sudo-password-lookup "Password:")
                  "newpass"))
   (with-temp-buffer
     (insert-file-contents me/ghostel-sudo-authinfo-file)
     (should (eq (count-matches "port sudo") 1)))))

(ert-deftest terminal-sudo-cache-skips-immediate-retry ()
  (terminal-test-with-authinfo
   (me/ghostel--sudo-password-save "Password:" "cached")
   (with-temp-buffer
     (insert "sudo true\nPassword:")
     (should (equal (me/ghostel--sudo-password-cached "Password:")
                    "cached"))
     (should-not (me/ghostel--sudo-password-cached "Password:")))))

(ert-deftest terminal-sudo-source-ignores-non-sudo ()
  (with-temp-buffer
    (insert "ssh host\nuser@host's password:")
    (should-not (me/ghostel-sudo-password-source
                 "user@host's password:"))))
