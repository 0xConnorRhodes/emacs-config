;;; locked-mode.el --- buffer lock: seal process input + kill protection -*- lexical-binding: t; -*-
;;;
;;; `me/locked-mode' seals a buffer so no keystroke can reach its process
;;; (a coding agent running in a ghostel terminal, a long download, ...),
;;; and the buffer cannot be killed, until it is explicitly unlocked.
;;;
;;; Why not `read-only-mode'?  `buffer-read-only' only blocks direct text
;;; insertion — in a terminal (ghostel) keystrokes go to the PTY via the
;;; terminal's semi-char keymap, not via buffer insertion, so read-only does
;;; nothing to stop you typing at an agent.
;;;
;;; Design.  An earlier version of this mode swallowed EVERY keystroke with a
;;; catch-all `[t] -> ignore' keymap and turned meow OFF.  That sealed the
;;; process but also sealed the user IN: every navigation command lives in
;;; meow's state keymaps (SPC leader for buffers/splits, C-ijkl windmove,
;;; s-u/s-o buffer cycling, s-M-ijkl splits), so disabling meow left no way
;;; to leave the buffer.  This version does the opposite — meow stays ON and
;;; full navigation is retained; only the input path that would type into the
;;; buffer's process is sealed.
;;;
;;; How the seal works:
;;;   - On lock the buffer is switched to meow NORMAL state, so you
;;;     immediately have full normal-mode command access (SPC leader for
;;;     buffers/splits, ijkl motion, etc.).  For a ghostel buffer this also
;;;     fires `meow-insert-exit-hook' -> `ghostel-emacs-mode', beginning the
;;;     seal.
;;;   - ghostel buffers are forced into `ghostel-emacs-mode' (read-only: keys
;;;     are not forwarded to the PTY), and the buffer-local meow-sync hooks
;;;     that would switch back to `ghostel-semi-char-mode' on insert-entry
;;;     are detached for the duration, so entering meow insert cannot reopen
;;;     the PTY.  Both are restored on unlock.
;;;   - A buffer-local `pre-command-hook' backstop neutralizes any command
;;;     that would send input to the process — `self-insert-command' and any
;;;     `ghostel*-send*' command (e.g. `ghostel--send-event',
;;;     `ghostel-send-string') — so even if an input mode is somehow
;;;     reactivated nothing reaches the PTY.  This also covers non-terminal
;;;     buffers (you simply cannot type into a locked buffer).
;;;
;;; Navigating away from a locked buffer (meow stays on, so all of these
;;; work; bound in keybinds.el / windows-setup.el):
;;;   s-u / s-o           — previous / next buffer           (global; insert)
;;;   C-i/C-k/C-j/C-l     — windmove up/down/left/right      (every state)
;;;   s-M-i/k/j/l         — split above/below/left/right     (every state)
;;;   SPC b b / b n       — switch-to-buffer / next-buffer   (leader, normal)
;;;   SPC w v / w s       — split-window-right / below       (leader, normal)
;;;   s-k                 — escape to normal state (for SPC leader access)
;;;
;;; Indicator: a red " L " block at the front of the mode-line, mirroring the
;;; meow state indicators' style (tokyonight-moon palette).
;;;
;;; Keys:
;;;   s-l  — toggle locked mode from anywhere (normal / motion / insert,
;;;          including a ghostel terminal in insert state)
;;;
;;; Note that it is possible to enter insert mode while a buffer is locked. This is intentional. It allows for scrolling within an open code buffer while it is still locked from other input.

;;; Code:

(declare-function meow-mode              "meow-core")
(declare-function meow-normal-mode       "meow-core")
(declare-function ghostel-emacs-mode     "ghostel")
(declare-function ghostel-semi-char-mode "ghostel")

;; Meow's state keymap variables and insert hooks (defined when meow loads).
;; Declared as silent free vars so byte-compilation is warning-free; the
;; bindings are installed at runtime under `with-eval-after-load' below.
(defvar meow-normal-state-keymap)
(defvar meow-motion-state-keymap)
(defvar meow-insert-state-keymap)
(defvar meow-insert-enter-hook)
(defvar meow-insert-exit-hook)

(defgroup me/locked nil
  "Buffer lock: seal process input and prevent buffer deletion."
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

;; T during the lock iff the buffer was a ghostel terminal when locked, so
;; `me/locked--unseal' knows to restore the meow-sync hooks + input mode.
(defvar me/locked--was-ghostel nil
  "Buffer-local: non-nil while locked if the buffer is a ghostel terminal.")
(make-variable-buffer-local 'me/locked--was-ghostel)

(defvar me/locked--shutting-down nil
  "Non-nil while Emacs is shutting down, so locked buffers can be killed.")

;;; --- the lock keymap ------------------------------------------------------
;; Minimal: only carries the toggle as a fallback for non-meow contexts.
;; Meow is NOT disabled while locked, so meow's state keymaps stay active and
;; all navigation (SPC leader, C-ijkl windmove, s-u/s-o, s-M-ijkl splits)
;; keeps working.  Input is sealed at the process/input-mode level instead
;; (see `me/locked--seal' and `me/locked--guard').

(defvar me/locked-mode-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "s-l") #'me/locked-toggle)
    map)
  "Keymap active while `me/locked-mode' is on.
Navigation is handled by meow (kept on while locked); this map only
carries the toggle as a fallback for non-meow contexts.")

;;;###autoload
(define-minor-mode me/locked-mode
  "Seal the current buffer: no input reaches its process, and it cannot be killed.
On lock the buffer is switched to meow NORMAL state, so you immediately
have full normal-mode command access (SPC leader for buffers/splits,
ijkl motion).  Meow stays ON.  For a ghostel terminal the PTY is sealed
by forcing `ghostel-emacs-mode' and detaching the insert->semi-char
sync; a pre-command backstop blocks any `self-insert-command' or
`ghostel*-send*' command as defense in depth.

Unlock with `s-l'.  The mode-line shows a red \" L \" block while active.

\\{me/locked-mode-map}"
  :lighter nil                               ; shown via the red indicator below
  :keymap me/locked-mode-map
  (if me/locked-mode
      (progn
        (me/locked--seal)
        (add-hook 'pre-command-hook #'me/locked--guard nil t)
        ;; Buffer-local: only this buffer's kills are guarded.
        (add-hook 'kill-buffer-query-functions #'me/locked--block-kill nil t))
    (remove-hook 'pre-command-hook #'me/locked--guard t)
    (remove-hook 'kill-buffer-query-functions #'me/locked--block-kill t)
    (me/locked--unseal)))

;;;###autoload
(defun me/locked-toggle ()
  "Toggle `me/locked-mode' on the current buffer."
  (interactive)
  (me/locked-mode (if me/locked-mode -1 1))
  (message (if me/locked-mode
               "Buffer locked: input sealed (s-l to unlock)."
             "Buffer unlocked.")))

;;; --- input seal -----------------------------------------------------------
;; The seal has two layers.  (1) For ghostel buffers we switch the terminal
;; into `ghostel-emacs-mode' (read-only: nothing is forwarded to the PTY) and
;; detach the buffer-local meow-sync hooks installed by `me/ghostel-meow-sync'
;; (terminal.el) so that entering meow insert can't switch it back to
;; semi-char.  (2) A `pre-command-hook' backstop (`me/locked--guard') catches
;; any input-sending command regardless of input mode, covering both terminal
;; send paths (`ghostel*-send*') and plain `self-insert-command' in ordinary
;; buffers.  Layer (2) alone would suffice, but layer (1) is the clean
;; intent-revealing path and keeps the buffer's cursor/input-mode consistent
;; while locked.

(defun me/locked--seal ()
  "Seal the current buffer's input path.
Switches the buffer to meow NORMAL state (so normal-mode commands — SPC
leader for buffers/splits, ijkl motion — are immediately available), then
for ghostel buffers forces read-only `ghostel-emacs-mode' and detaches the
meow-sync hooks that would switch back to semi-char on insert-entry.

Switching to normal fires `meow-insert-exit-hook' (-> `ghostel-emacs-mode'
for a ghostel buffer that was in insert state), so the PTY begins sealing
before the hooks are detached; the explicit `ghostel-emacs-mode' call
below covers buffers that were not in insert state."
  (when (eq major-mode 'ghostel-mode)
    (setq me/locked--was-ghostel t))
  ;; Switch to normal state first: gives full normal-mode command access and,
  ;; for a ghostel buffer in insert state, fires insert-exit -> emacs mode.
  (when (and (bound-and-true-p meow-mode)
             (fboundp 'meow-normal-mode)
             (not (bound-and-true-p meow-normal-mode)))
    (meow-normal-mode 1))
  (when me/locked--was-ghostel
    (when (fboundp 'ghostel-emacs-mode)
      (ghostel-emacs-mode))
    ;; Prevent insert-state from reopening the PTY while locked.  These were
    ;; added buffer-locally by `me/ghostel-meow-sync' on ghostel-mode-hook.
    (remove-hook 'meow-insert-enter-hook #'ghostel-semi-char-mode t)
    (remove-hook 'meow-insert-exit-hook  #'ghostel-emacs-mode t)))

(defun me/locked--unseal ()
  "Undo `me/locked--seal'.
For ghostel buffers: restore the meow-sync hooks and, if currently in meow
insert state, reopen semi-char (the normal typing mode)."
  (when me/locked--was-ghostel
    (setq me/locked--was-ghostel nil)
    (add-hook 'meow-insert-enter-hook #'ghostel-semi-char-mode nil t)
    (add-hook 'meow-insert-exit-hook  #'ghostel-emacs-mode nil t)
    ;; If still in insert state after unlock, reopen the typing input mode.
    (when (and (bound-and-true-p meow-mode)
               (fboundp 'ghostel-semi-char-mode)
               (bound-and-true-p meow-insert-mode))
      (ghostel-semi-char-mode))))

(defun me/locked--send-input-p (cmd)
  "Return non-nil if CMD would send input to the buffer's process."
  (or (eq cmd 'self-insert-command)
      (eq cmd 'ghostel-semi-char-mode)       ; would unseal the PTY
      (and (symbolp cmd)
           ;; ghostel--send-event, ghostel-send-string, ghostel--send-raw, ...
           (string-match-p "\\`ghostel.*send" (symbol-name cmd)))))

(defun me/locked--guard ()
  "Pre-command hook: neutralize input-sending commands in a locked buffer.
Runs buffer-locally (installed by `me/locked-mode').  Rewrites
`this-command' to `ignore' so the original command never executes."
  (when (me/locked--send-input-p this-command)
    (setq this-command 'ignore)))

;;; --- kill protection ------------------------------------------------------
(defun me/locked--block-kill ()
  "Prevent killing the current buffer while it is locked.
Returns nil (blocking the kill) unless Emacs is shutting down.
Installed buffer-locally by `me/locked-mode'."
  (cond
   (me/locked--shutting-down t)
   ((not me/locked-mode) t)
   (t
    (message "Buffer %S is locked; unlock with s-l before killing it."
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
;; (where SPC would otherwise be sent to the shell).  Meow is left ON while
;; locked, so this binding (not the minor-mode map) is what handles s-l in a
;; locked buffer.
(with-eval-after-load 'meow-keymap
  (dolist (map (list meow-normal-state-keymap
                     meow-motion-state-keymap
                     meow-insert-state-keymap))
    (define-key map (kbd "s-l") #'me/locked-toggle)))

(provide 'locked-mode)
;;; locked-mode.el ends here
