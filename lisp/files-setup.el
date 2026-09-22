;;; files-setup.el --- file handling: autosave, backups, kill-save -*- lexical-binding: t; -*-
;;;
;;; Coexists with the notes-syncd daemon the same way the old org-setup.el
;;; file block did:
;;;
;;;   1. No auxiliary files. Backups (file~), auto-save files (#file#), and
;;;      lockfiles (.#file) are all disabled — the daemon watches only the
;;;      real file, and detects active editing by mtime (a file written
;;;      within the last ~3s is assumed to be mid-edit).
;;;   2. Auto-save to the real file. `auto-save-visited-mode' writes every
;;;      file-visiting buffer to its visited file on a short idle timer, so
;;;      disk mirrors the screen with no manual C-x C-s. This applies to
;;;      ALL file types, not just org.
;;;   3. global-auto-revert-mode reloads buffers when the daemon writes a
;;;      remote change to disk (only for clean buffers).
;;;
;;; NOTE: do NOT set `auto-save-default' to nil — that disables the entire
;;; auto-save mechanism that `auto-save-visited-mode' depends on (verified:
;;; with it nil, autosave never fires). The #file# files are eliminated by
;;; `auto-save-visited-mode' itself, which sets buffer-auto-save-file-name
;;; to nil so no separate #file# is ever created.

;;; --- no auxiliary files + auto-save the visited file ---------------------
;; All three settings live in `files.el'; grouped here because they only
;; make sense together (see daemon-coexistence notes above).
;;
;; `auto-save-interval' / `auto-save-timeout' are BOTH 0 on purpose. Those
;; two drive the C-level `do-auto-save' (the #file# recovery-file mechanism),
;; which here does no useful work — `auto-save-visited-mode' already writes the
;; real file on a Lisp idle timer — but which still emits the "Auto-saving...
;; done" echo message on every fire. That message can't be silenced with
;; `inhibit-message' advice: the idle/keystroke timer in keyboard.c calls the
;; C primitive `Fdo_auto_save' directly, never through the Lisp `do-auto-save'
;; symbol, so symbol-level advice simply never runs. Zeroing both triggers
;; (0, not nil — the C vars are typed integer and reject nil) stops it firing
;; at all. Real saving is handled entirely by `auto-save-visited-mode' (its own
;; idle timer calling `save-some-buffers', cadence set by
;; `auto-save-visited-interval') plus the kill-buffer hook below.
(use-package files
  :ensure nil
  :custom
  (make-backup-files nil)             ; no file~, file.~N~
  (create-lockfiles nil)              ; no .#file lock symlinks
  (auto-save-interval 0)              ; don't fire C-level do-auto-save
  (auto-save-timeout 0)               ;   (it only makes noise + #file# files)
  (auto-save-visited-interval 1)      ; save visited files after ~1s idle
  (save-silently t)                   ; no "Saving file ..." echo on each save
                                     ;   (error messages still print)
  :hook (after-init . auto-save-visited-mode))

;;; --- silence the "Wrote <file>" flash -------------------------------------
;; `save-silently' suppresses "Saving file ..." at the source, but the
;; "Wrote <file>" message is emitted from C by `write-region' (a C primitive),
;; then cleared by Lisp after the fact — leaving a brief echo-area flash on
;; every save. Binding `inhibit-message' around `basic-save-buffer' (the
;; terminal call of every save path: auto-save-visited timer -> save-some-
;; buffers -> save-buffer -> basic-save-buffer, and the kill-buffer hook ->
;; save-buffer -> basic-save-buffer) prevents the C `write-region' from
;; displaying it at all. No flash. Errors still surface: they are signaled
;; up the stack past this `let', so the command loop shows them with
;; inhibit-message nil. (Verified by the same mechanism proven for the C
;; `do-auto-save' message: inhibit-message suppresses C `message()' calls.)
(defun me/silent-save-buffer (orig-fn &rest args)
  "Call ORIG-FN with echo-area messages suppressed."
  (let ((inhibit-message t))
    (apply orig-fn args)))

(advice-add 'basic-save-buffer :around #'me/silent-save-buffer)

;;; --- save on kill: no waiting for the idle timer -------------------------
;; auto-save-visited-mode only fires after ~1s idle, so killing a buffer
;; immediately after editing would otherwise prompt "buffer modified; kill
;; anyway?". This runs on kill-buffer-query-functions (before that prompt),
;; saves the buffer synchronously, and lets the kill proceed with the file
;; already written. Returning t always permits the kill.
(defun me/save-visiting-buffer-before-kill ()
  "Save the current buffer if it's a modified file-visiting buffer."
  (when (and (buffer-file-name) (buffer-modified-p))
    (save-buffer))
  t)

(add-hook 'kill-buffer-query-functions #'me/save-visiting-buffer-before-kill)

;;; --- auto-create missing parent dirs on save -----------------------------
;; Emacs 28+ prompts ("Create directory and its parents?") when saving to a
;; nonexistent directory. Silent creation matters more here than in stock
;; Emacs: auto-save-visited-mode fires on an idle timer, so the prompt would
;; block autosave too. `make-directory' with PARENTS non-nil is a no-op when
;; the dir already exists.
(defun me/create-missing-dirs-before-save ()
  "Create the visited file's directory if it doesn't exist."
  (when buffer-file-name
    (let ((dir (directory-file-name (file-name-directory buffer-file-name))))
      (unless (file-exists-p dir)
        (make-directory dir t)))))

(add-hook 'before-save-hook #'me/create-missing-dirs-before-save)

(provide 'files-setup)
