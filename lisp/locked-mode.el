;;; locked-mode.el --- buffer lock: total input + kill protection -*- lexical-binding: t; -*-
;;;
;;; `me/locked-mode' makes a buffer temporarily untouchable: no keystroke
;;; reaches the buffer's process or major mode, and the buffer cannot be
;;; killed, until it is explicitly unlocked.  Designed for buffers running
;;; long tasks (a coding agent, a download in a terminal) where stray
;;; keypresses must not interrupt the process and the buffer must not be
;;; accidentally closed.
;;;
;;; Why not just `read-only-mode'?  `buffer-read-only' only blocks direct
;;; text editing — in a terminal (ghostel/term) keystrokes go to the PTY via
;;; the terminal keymap, not via buffer insertion, so read-only does nothing
;;; to stop you from typing at an agent.  This mode intercepts keys at the
;;; keymap level instead, so nothing gets through.
;;;
;;; Indicator: a red " L " block at the front of the mode-line, mirroring the
;;; meow state indicators' style (tokyonight-moon palette).  Meow is turned
;;; OFF in the buffer while locked (its state keymaps live in
;;; `emulation-mode-map-alists', which sit ABOVE minor-mode maps, so they
;;; would otherwise intercept); it is restored to its prior state on unlock.
;;;
;;; Keys (see keybinds.el / the `s-' family):
;;;   s-l  — toggle locked mode from anywhere (normal / motion / insert,
;;;          including a ghostel terminal in insert state)
;;;   q    — unlock from within a locked buffer (conventional alias of s-l)

;;; Code:

(declare-function meow-mode "meow-core")

;; Meow's state keymap variables (defined when `meow-keymap' loads).  Declared
;; as silent free vars so byte-compilation is warning-free; the bindings are
;; installed at runtime under `with-eval-after-load 'meow-keymap' below.
(defvar meow-normal-state-keymap)
(defvar meow-motion-state-keymap)
(defvar meow-insert-state-keymap)

(defgroup me/locked nil
  "Buffer lock: block all input and prevent buffer deletion."
  :group 'convenience)

(defface me/locked-indicator
  '((((class color) (min-colors 88))
     :background "#ff3b3b" :foreground "#1e2030" :weight bold)
    (t :inverse-video t :weight bold))
  "Face for the `me/locked-mode' mode-line indicator (red block).
Uses a saturated tokyonight-family red so it reads as an alarm state,
distinct from meow's beacon indicator (#ff757f)."
  :group 'me/locked)

(defcustom me/locked-indicator-text " L "
  "Text shown inside the red indicator block when a buffer is locked."
  :type 'string
  :group 'me/locked)

;; Saved across the lock so unlock restores the exact prior editing mode.
(defvar me/locked--prior-meow-mode nil
  "Buffer-local record of `meow-mode' before locking, restored on unlock.")
(make-variable-buffer-local 'me/locked--prior-meow-mode)

(defvar me/locked--shutting-down nil
  "Non-nil while Emacs is shutting down, so locked buffers can be killed.")

;;; --- the lock keymap ------------------------------------------------------
;; Catch-all keymap: every key is silently ignored except the unlock keys.
;; Installed via `define-minor-mode' :keymap, so it lives in
;; `minor-mode-map-alist' — above the buffer's local (major-mode) keymap.
;; Meow is turned OFF in the buffer while locked, so meow's state keymaps
;; (in `emulation-mode-map-alists', which would otherwise outrank minor-mode
;; maps) are absent.  Net effect: only this keymap is consulted for command
;; and self-insert keys, and its [t] catch-all swallows everything.
;;
;; Mouse-wheel scrolling is intentionally left reachable so a long-running
;; buffer (agent transcript, download log) can still be read while locked.

(defvar me/locked-mode-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "s-l")        #'me/locked-toggle)
    (define-key map "q"                #'me/locked-toggle)
    (define-key map [wheel-up]         #'scroll-down-command)
    (define-key map [wheel-down]       #'scroll-up-command)
    (define-key map [wheel-left]       #'scroll-right)
    (define-key map [wheel-right]      #'scroll-left)
    (define-key map [mouse-4]          #'scroll-down-command)
    (define-key map [mouse-5]          #'scroll-up-command)
    (define-key map [t]                #'ignore)   ; swallow everything else
    map)
  "Keymap active while `me/locked-mode' is on.
Everything is silently ignored except the unlock keys (`s-l', `q') and
mouse-wheel scrolling.")

;;;###autoload
(define-minor-mode me/locked-mode
  "Lock the current buffer: block ALL keystrokes and prevent it from being killed.
No input reaches the buffer's process or major mode — useful for a buffer
running a long task (coding agent, download) that you don't want to
accidentally interrupt or close.  Meow is disabled in the buffer for the
duration and restored on unlock.

Unlock with `s-l' or `q'.  The mode-line shows a red \" L \" block while
active.  Mouse-wheel scrolling still works so the buffer can be read.

\\{me/locked-mode-map}"
  :lighter nil                               ; shown via the red indicator below
  :keymap me/locked-mode-map
  (if me/locked-mode
      (progn
        (setq me/locked--prior-meow-mode (bound-and-true-p meow-mode))
        (when me/locked--prior-meow-mode
          (meow-mode -1))
        ;; Buffer-local: only this buffer's kills are guarded.
        (add-hook 'kill-buffer-query-functions #'me/locked--block-kill nil t))
    (remove-hook 'kill-buffer-query-functions #'me/locked--block-kill t)
    (when me/locked--prior-meow-mode
      (meow-mode 1))))

;;;###autoload
(defun me/locked-toggle ()
  "Toggle `me/locked-mode' on the current buffer."
  (interactive)
  (me/locked-mode (if me/locked-mode -1 1))
  (message (if me/locked-mode
               "Buffer locked: input blocked (s-l or q to unlock)."
             "Buffer unlocked.")))

(defun me/locked--block-kill ()
  "Prevent killing the current buffer while it is locked.
Returns nil (blocking the kill) unless Emacs is shutting down.
Installed buffer-locally by `me/locked-mode'."
  (cond
   (me/locked--shutting-down t)
   ((not me/locked-mode) t)
   (t
    (message "Buffer %S is locked; unlock with s-l or q before killing it."
             (buffer-name))
    nil)))

;;; --- shutdown escape hatch ------------------------------------------------
;; `kill-emacs-query-functions' runs once before Emacs exits.  Setting this
;; flag lets `me/locked--block-kill' stand aside so a locked buffer never
;; traps you in a running Emacs (you can always quit).
(defun me/locked--on-shutdown ()
  "Mark that Emacs is shutting down so locked buffers may be killed."
  (setq me/locked--shutting-down t))
(add-hook 'kill-emacs-query-functions #'me/locked--on-shutdown)

;;; --- mode-line indicator --------------------------------------------------
;; Prepended to the default `mode-line-format' once.  The construct evaluates
;; per-buffer but renders nothing unless `me/locked-mode' is on in that
;; buffer, so non-locked buffers are unaffected.  Guarded against
;; re-installation on `me/reload-config'.
(defvar me/locked--ml-installed nil
  "Non-nil after the locked indicator has been prepended to the mode-line.")

(unless me/locked--ml-installed
  (setq-default mode-line-format
                (cons '(:eval (when (bound-and-true-p me/locked-mode)
                               (propertize me/locked-indicator-text
                                           'face 'me/locked-indicator)))
                      (default-value 'mode-line-format)))
  (setq me/locked--ml-installed t))

;;; --- keybinding: s-l toggles lock from any meow state ---------------------
;; Mirrors windows-setup.el: bind on every meow state keymap so the toggle
;; works regardless of state, including a ghostel terminal in insert state
;; (where SPC would otherwise be sent to the shell).  Within a locked buffer
;; meow is off, so the locked keymap's own s-l / q bindings handle unlock.
(with-eval-after-load 'meow-keymap
  (dolist (map (list meow-normal-state-keymap
                     meow-motion-state-keymap
                     meow-insert-state-keymap))
    (define-key map (kbd "s-l") #'me/locked-toggle)))

(provide 'locked-mode)
;;; locked-mode.el ends here
