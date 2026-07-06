;;; windows-setup.el --- window mgmt: directional splits & movement -*- lexical-binding: t; -*-

;; Tell the byte/native compiler about meow's state keymaps without requiring
;; meow at compile time (installed by elpaca; not on `load-path' during batch
;; compilation). The bindings themselves are installed at runtime inside
;; `with-eval-after-load 'meow-keymap' below.
(defvar meow-normal-state-keymap)
(defvar meow-insert-state-keymap)
(defvar meow-motion-state-keymap)

;;; --- directional window movement (windmove) -------------------------------
;; Built-in `windmove' gives us windmove-{left,right,up,down}.
(use-package windmove
  :ensure nil
  :demand t
  :config
  (setq windmove-wrap-around t))

;;; --- directional splits ---------------------------------------------------
;; `split-window' is the built-in primitive all splits ultimately call.
;; With SIDE 'left 'right 'above or 'below it returns the new window.
;; Each command here splits in that direction AND selects the new
;; window — the cursor follows the split.

(defun cr/split-left ()
  "Split selected window to the left and switch to it."
  (interactive)
  (select-window (split-window nil nil 'left)))

(defun cr/split-right ()
  "Split selected window to the right and switch to it."
  (interactive)
  (select-window (split-window nil nil 'right)))

(defun cr/split-above ()
  "Split selected window above and switch to it."
  (interactive)
  (select-window (split-window nil nil 'above)))

(defun cr/split-below ()
  "Split selected window below and switch to it."
  (interactive)
  (select-window (split-window nil nil 'below)))

;;; --- focus follows creation -----------------------------------------------
;; The built-in `split-window-right' / `split-window-below' commands
;; (bound under SPC w v and SPC w s in keybinds.el) leave the cursor
;; in the original window. Wrap them so the cursor always lands in the
;; freshly created window, regardless of which command produced it.

(defun cr/select-returned-window (orig-fn &rest args)
  "Call ORIG-FN; if it returns a window, select it."
  (when-let ((win (apply orig-fn args)))
    (select-window win)
    win))

(advice-add 'split-window-right :around #'cr/select-returned-window)
(advice-add 'split-window-below :around #'cr/select-returned-window)

;;; --- close window / buffer (Cmd+W) ----------------------------------------
;; Closes the active split if multiple windows are open. Otherwise
;; kills the current buffer (so long as another buffer exists to take
;; its place). Does nothing when there is a single window and a single
;; buffer, so Cmd+W can never accidentally close the editor down to
;; nothing.
(defun cr/close-window-or-buffer ()
  "Close current window if there are several; else kill current buffer.
No-op when there is only one window and one buffer left."
  (interactive)
  (cond
   ((not (one-window-p))           (delete-window))
   ((> (length (buffer-list)) 1)   (kill-buffer (current-buffer)))
   (t (message "Last buffer; nothing to close."))))

;;; --- keybindings ----------------------------------------------------------
;; In Meow's normal/insert/motion states, the keymap is built with
;; `suppress-keymap', which binds the catch-all [t] to `undefined' and
;; so swallows any key not explicitly bound IN that state keymap. A
;; global minor-mode or `global-map' binding never gets reached. So we
;; install the bindings directly into each Meow state keymap.
;;
;; Cmd+Opt+hjkl  →  directional split (and switch to the new window)
;; C-hjkl        →  directional cursor move between windows
;; Cmd+W         →  close split, else kill buffer
(with-eval-after-load 'meow-keymap
  (dolist (map (list meow-normal-state-keymap
                     meow-insert-state-keymap
                     meow-motion-state-keymap))
    (define-key map (kbd "s-M-h") #'cr/split-left)
    (define-key map (kbd "s-M-l") #'cr/split-right)
    (define-key map (kbd "s-M-k") #'cr/split-above)
    (define-key map (kbd "s-M-j") #'cr/split-below)
    (define-key map (kbd "C-h")   #'windmove-left)
    (define-key map (kbd "C-j")   #'windmove-down)
    (define-key map (kbd "C-k")   #'windmove-up)
    (define-key map (kbd "C-l")   #'windmove-right)
    (define-key map (kbd "s-w")   #'cr/close-window-or-buffer)))

(provide 'windows-setup)
