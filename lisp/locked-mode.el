;;; locked-mode.el --- buffer lock: meow-normal navigation + kill protection -*- lexical-binding: t; -*-
;;;
;;; `me/locked-mode' freezes a buffer for safe observation while a
;;; background process (coding agent, build, download) runs in it.
;;;
;;; When locked:
;;;   - Meow stays ENABLED and forced into NORMAL state, so every
;;;     navigation shortcut works as usual: buffer cycling (s-u / s-o),
;;;     leader-key commands (SPC b b, SPC ., …), window movement
;;;     (C-ijkl), and mouse-wheel scrolling.
;;;   - INSERT state is blocked: any key that would enter insert
;;;     (e / d / s / …) bounces straight back to normal with a message,
;;;     so no typed input ever reaches the buffer's process (a ghostel
;;;     terminal's PTY, an eshell, etc.).  In a ghostel terminal normal
;;;     state already puts the terminal in emacs (read-only) mode, so
;;;     the PTY receives nothing regardless.
;;;   - The buffer cannot be killed until it is explicitly unlocked.
;;;
;;; Typical workflow: lock a terminal running a long job, switch away
;;; with s-o / s-u, check back periodically to read progress — zero
;;; risk of accidentally typing into the terminal.
;;;
;;; Why not just `read-only-mode'?  In a terminal (ghostel/term)
;;; keystrokes go to the PTY via the terminal keymap, not via buffer
;;; insertion, so `buffer-read-only' does nothing to stop you from
;;; typing at an agent.  Forcing meow NORMAL state (which switches
;;; ghostel to emacs mode) and blocking insert entry is what actually
;;; keeps keystrokes away from the process.
;;;
;;; Indicator: a red " L " block at the front of the mode-line.
;;;
;;; Keys (bound via the meow state keymaps in keybinds.el / windows-setup.el):
;;;   s-l  — toggle locked mode from anywhere (normal / motion / insert)
;;;   q    — unlock from within a locked buffer (alias of s-l)

;;; Code:

(declare-function meow-mode             "meow-core")
(declare-function meow--switch-state    "meow-util")
(declare-function meow--current-state   "meow-util")

;; Meow's state keymap variables (defined when `meow-keymap' loads).
(defvar meow-normal-state-keymap)
(defvar meow-motion-state-keymap)
(defvar meow-insert-state-keymap)

(defface me/locked-indicator
  '((((class color) (min-colors 88))
     :background "#ff3b3b" :foreground "#1e2030" :weight bold)
    (t :inverse-video t :weight bold))
  "Face for the `me/locked-mode' mode-line indicator (red block).
Uses a saturated tokyonight-family red so it reads as an alarm state,
distinct from meow's beacon indicator (#ff757f)."
  :group 'convenience)

(defcustom me/locked-indicator-text " L "
  "Text shown inside the red indicator block when a buffer is locked."
  :type 'string
  :group 'convenience)

;; Saved across the lock so unlock restores the exact prior meow state.
(defvar me/locked--prior-meow-state nil
  "Buffer-local record of the meow state symbol before locking.
Restored on unlock.  nil if meow was off when the buffer was locked.")
(make-variable-buffer-local 'me/locked--prior-meow-state)

(defvar me/locked--shutting-down nil
  "Non-nil while Emacs is shutting down, so locked buffers can be killed.")

;;; --- the lock keymap ------------------------------------------------------
;; Only claims mouse-wheel events so they scroll the buffer (not the
;; terminal process).  Meow's normal-state keymap — which lives in
;; `emulation-mode-map-alists' (higher precedence than minor-mode
;; maps) — handles all keyboard input: navigation, leader keys,
;; window movement, and the s-l / q unlock shortcuts.  suppress-keymap
;; in meow normal does NOT swallow non-printing mouse events, so they
;; fall through to this minor-mode map.

(defvar me/locked-mode-map
  (let ((map (make-sparse-keymap)))
    (define-key map [wheel-up]         #'scroll-down-command)
    (define-key map [wheel-down]       #'scroll-up-command)
    (define-key map [wheel-left]       #'scroll-right)
    (define-key map [wheel-right]      #'scroll-left)
    (define-key map [mouse-4]          #'scroll-down-command)
    (define-key map [mouse-5]          #'scroll-up-command)
    map)
  "Keymap active while `me/locked-mode' is on.
Claims only mouse-wheel events so they scroll the buffer instead of
reaching the terminal process.  Keyboard input is handled entirely by
meow's normal-state keymap.")

;;;###autoload
(define-minor-mode me/locked-mode
  "Lock the current buffer for safe observation.
Meow stays enabled in NORMAL state so all navigation works (buffer
switching, window movement, leader-key commands, scrolling).  INSERT
state is blocked — any key that would enter insert bounces back to
normal — so no typed input reaches the buffer's process.  Useful for
monitoring a terminal job without risking accidental keystrokes.  The
buffer cannot be killed while locked.

Unlock with `s-l' or `q'.  The mode-line shows a red \" L \" block
while active.

\\{me/locked-mode-map}"
  :lighter nil                               ; shown via the red indicator below
  :keymap me/locked-mode-map
  (if me/locked-mode
      ;; --- LOCK --------------------------------------------------------
      (progn
        (setq me/locked--prior-meow-state
              (when (bound-and-true-p meow-mode)
                (meow--current-state)))
        ;; Force NORMAL state: puts a ghostel terminal in emacs (read-only)
        ;; mode and makes meow's normal keymap the active one so every
        ;; navigation shortcut works.
        (when (bound-and-true-p meow-mode)
          (meow--switch-state 'normal))
        ;; Block insert entry: bounce straight back to normal.
        (add-hook 'meow-insert-enter-hook #'me/locked--block-insert nil t)
        ;; Redirect a plain `q' press to the unlock toggle.
        (add-hook 'pre-command-hook #'me/locked--redirect-q nil t)
        ;; Buffer-local: only this buffer's kills are guarded.
        (add-hook 'kill-buffer-query-functions #'me/locked--block-kill nil t))
    ;; --- UNLOCK -------------------------------------------------------
    (remove-hook 'meow-insert-enter-hook #'me/locked--block-insert t)
    (remove-hook 'pre-command-hook #'me/locked--redirect-q t)
    (remove-hook 'kill-buffer-query-functions #'me/locked--block-kill t)
    (when (and (bound-and-true-p meow-mode) me/locked--prior-meow-state)
      (meow--switch-state me/locked--prior-meow-state))))

;;;###autoload
(defun me/locked-toggle ()
  "Toggle `me/locked-mode' on the current buffer."
  (interactive)
  (me/locked-mode (if me/locked-mode -1 1))
  (message (if me/locked-mode
               "Buffer locked: navigation only (s-l or q to unlock)."
             "Buffer unlocked.")))

(defun me/locked--block-insert ()
  "Bounce back to NORMAL state if insert was entered in a locked buffer.
Runs on the buffer-local `meow-insert-enter-hook'.  Ensures no typed
input ever reaches the buffer's process — the brief insert entry is
synchronous, so no user keystroke leaks through before we switch back."
  (when me/locked-mode
    (meow--switch-state 'normal)
    (message "Buffer locked: insert blocked (s-l or q to unlock).")))

(defun me/locked--redirect-q ()
  "In a locked buffer, redirect a plain `q' to the unlock toggle.
Provides the conventional \"q to quit\" shortcut.  Installed
buffer-locally on `pre-command-hook'; fires only when this buffer is
current and the last key was a bare lowercase q (no modifiers)."
  (when (and me/locked-mode
             (eq last-input-event ?q))
    (setq this-command #'me/locked-toggle)))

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
;; (where SPC would otherwise be sent to the shell).
(with-eval-after-load 'meow-keymap
  (dolist (map (list meow-normal-state-keymap
                     meow-motion-state-keymap
                     meow-insert-state-keymap))
    (define-key map (kbd "s-l") #'me/locked-toggle)))

(provide 'locked-mode)
;;; locked-mode.el ends here
