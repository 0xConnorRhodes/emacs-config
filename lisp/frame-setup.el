;;; frame-setup.el --- persist initial frame geometry across restarts -*- lexical-binding: t; -*-
;;;
;;; macOS Emacs doesn't remember window position/size on its own. Save
;;; the selected frame's (left, top, width, height) to
;;; `user-emacs-directory'/frame-state on exit, and on the next launch
;;; restore them by populating `initial-frame-alist' BEFORE the initial
;;; frame is created (called from early-init.el, so no resize flicker).

(require 'cl-lib)

(defconst me/frame-state-file
  (expand-file-name "frame-state" user-emacs-directory))

(defun me/load-frame-state ()
  "Return saved frame geometry as an alist, or nil if none / unreadable."
  (when (file-exists-p me/frame-state-file)
    (with-temp-buffer
      (insert-file-contents me/frame-state-file)
      (ignore-errors (read (current-buffer))))))

(defun me/restore-frame-state ()
  "Populate `initial-frame-alist' from the saved frame geometry."
  (when-let* ((params (me/load-frame-state)))
    (dolist (key '(left top width height))
      (when-let* ((cell (assq key params)))
        (setf (alist-get key initial-frame-alist) (cdr cell))))))

(defun me/save-frame-state ()
  "Write the selected frame's geometry to `me/frame-state-file'.
No-op outside a graphical display."
  (when (display-graphic-p)
    (let ((f (selected-frame)))
      (with-temp-file me/frame-state-file
        (insert (prin1-to-string
                 (list (cons 'left   (frame-parameter f 'left))
                       (cons 'top    (frame-parameter f 'top))
                       (cons 'width  (frame-parameter f 'width))
                       (cons 'height (frame-parameter f 'height)))))))))

(add-hook 'kill-emacs-hook #'me/save-frame-state)

(provide 'frame-setup)
