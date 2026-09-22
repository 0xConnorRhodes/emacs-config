;;; windows-setup.el --- window mgmt: directional splits & movement -*- lexical-binding: t; -*-

;; Tell the byte/native compiler about meow's state keymaps without requiring
;; meow at compile time (installed by package.el; not on `load-path' during batch
;; compilation). The bindings themselves are installed at runtime inside
;; `with-eval-after-load 'meow-keymap' below.
(defvar meow-normal-state-keymap)
(defvar meow-insert-state-keymap)
(defvar meow-motion-state-keymap)
;; Meow's authoritative current-state symbol (`normal'/`insert'/`motion'/...);
;; consulted by `me/clone-to-indirect' to detect an insert-mode source pane.
;; NOTE: the `meow-insert-mode' minor-mode variable is an unreliable signal —
;; it reads nil even while in insert state — so `meow--current-state' is the
;; only correct way to ask "what state is this buffer in?".
(defvar meow--current-state)
(defvar eshell-mode-map)

;; Internal state switcher (defined when meow loads); called at runtime from
;; `me/clone-to-indirect' to drop a freshly cloned pane into normal state.  We
;; use `meow--switch-state' rather than `(meow-normal-mode 1)' on purpose: the
;; latter self-disables (via `meow--disable-current-state') when the clone is
;; already in normal state, leaving the modeline showing NORMAL while the normal
;; keymap is inactive and keys fall through to `self-insert-command'.
;; Ghostel (loaded at runtime via use-package in terminal.el; not on
;; `load-path' during batch compilation).
(declare-function meow--switch-state "meow-util")
(declare-function ghostel-send-string "ghostel")

;;; --- directional window movement (windmove) -------------------------------
;; Built-in `windmove' gives us windmove-{left,right,up,down}.  Wrap is
;; disabled on purpose: pressing a direction at the frame edge should be a
;; no-op, never jump focus to the opposite side of the layout.
(use-package windmove
  :ensure nil
  :demand t
  :config
  (setq windmove-wrap-around nil))

;;; --- independent meow state per split (indirect clones) -------------------
;; Meow state lives in buffer-local variables, so two windows showing the
;; same buffer share it: switching to insert in one pane also flips the
;; other (same keymap, same modeline tag).  To give each pane its own
;; state — point, mark, narrowing, and every meow variable — while still
;; viewing the same underlying text, the new window's buffer is replaced
;; with an *indirect buffer*: a separate buffer object that shares text
;; with its base but has independent buffer-locals.  Edits still
;; propagate (it's the same text); only per-pane state diverges.
;;
;; `make-indirect-buffer' is called with its CLONE flag non-nil (the 3rd
;; arg, `t').  CLONE nil resets the new buffer to `fundamental-mode' and
;; default minor modes — which breaks font-lock: the clone loses its
;; major mode (so org-mode, its keymap, and fontification go away) and
;; re-enabling the major mode trips jit-lock's refusal ("Not enabling
;; jit-lock: it does not work in indirect buffer").  CLONE non-nil copies
;; the base's major/minor modes and buffer-locals *by value* (without
;; re-invoking the mode functions), so the clone comes up in org-mode with
;; font-lock already active — no jit-lock message, working highlighting.
;; This is exactly what the built-in `clone-indirect-buffer' does.

(defun me/clone-to-indirect ()
  "Replace the selected window's buffer with an indirect clone.
The clone shares text with the base buffer (so edits propagate) but
has its own buffer-local state — point, mark, narrowing, and every
meow state variable — so each split viewing the same file gets an
independent meow mode.  When the source pane is in meow INSERT state,
the clone is dropped into NORMAL state instead (the original pane is
left untouched in insert), so splitting a buffer you're typing in
yields a normal-mode pane ready for navigation.  No-op for non-file
buffers (terminals, dired, dashboards) so terminal/eshell semantics
aren't disturbed."
  (let* ((buf (window-buffer))
         (base (or (buffer-base-buffer buf) buf))
         (src-insert (eq meow--current-state 'insert)))
    (when (and (buffer-live-p base)
               (buffer-file-name base))
      (let ((clone (make-indirect-buffer
                    base
                    (generate-new-buffer-name (buffer-name base))
                    t)))
        (set-window-buffer (selected-window) clone)
        (when src-insert
          (with-current-buffer clone
            (meow--switch-state 'normal)))
        clone))))

;;; --- directional splits ---------------------------------------------------
;; `split-window' is the built-in primitive all splits ultimately call.
;; With SIDE 'left 'right 'above or 'below it returns the new window.
;; Each command here splits in that direction, selects the new window
;; (the cursor follows the split), and replaces its buffer with an
;; indirect clone so the new pane gets its own meow state.

(defun me/split-left ()
  "Split selected window to the left, switch to it, and clone to indirect."
  (interactive)
  (select-window (split-window nil nil 'left))
  (me/clone-to-indirect))

(defun me/split-right ()
  "Split selected window to the right, switch to it, and clone to indirect."
  (interactive)
  (select-window (split-window nil nil 'right))
  (me/clone-to-indirect))

(defun me/split-above ()
  "Split selected window above, switch to it, and clone to indirect."
  (interactive)
  (select-window (split-window nil nil 'above))
  (me/clone-to-indirect))

(defun me/split-below ()
  "Split selected window below, switch to it, and clone to indirect."
  (interactive)
  (select-window (split-window nil nil 'below))
  (me/clone-to-indirect))

;;; --- focus follows creation -----------------------------------------------
;; The built-in `split-window-right' / `split-window-below' commands
;; (bound under SPC w v and SPC w s in keybinds.el) leave the cursor
;; in the original window. Wrap them so the cursor always lands in the
;; freshly created window AND the new pane gets its own meow state via
;; an indirect clone (see `me/clone-to-indirect').

(defun me/select-returned-window (orig-fn &rest args)
  "Call ORIG-FN; if it returns a window, select it and clone to indirect."
  (when-let* ((win (apply orig-fn args)))
    (select-window win)
    (me/clone-to-indirect)
    win))

(advice-add 'split-window-right :around #'me/select-returned-window)
(advice-add 'split-window-below :around #'me/select-returned-window)

;;; --- close window / buffer (Cmd+W) ----------------------------------------
;; Closes the active split if multiple windows are open. Otherwise
;; kills the current buffer (so long as another buffer exists to take
;; its place). Does nothing when there is a single window and a single
;; buffer, so Cmd+W can never accidentally close the editor down to
;; nothing.
(defun me/close-window-or-buffer ()
  "Close current window if there are several; else kill current buffer.
No-op when there is only one window and one buffer left."
  (interactive)
  (cond
   ((not (one-window-p))           (delete-window))
   ((> (length (buffer-list)) 1)   (kill-buffer (current-buffer)))
   (t (message "Last buffer; nothing to close."))))

(defun me/kill-buffer-and-close-window ()
  "Kill the current buffer, then close the window if others remain.
Cmd+Shift+W: same as `me/close-window-or-buffer' but the buffer dies
too even when a window is closed.  With a single window the buffer is
killed and the next buffer takes its place.  Same guard as Cmd+W:
never kills the last remaining buffer."
  (interactive)
  (if (and (one-window-p) (<= (length (buffer-list)) 1))
      (message "Last buffer; nothing to close.")
    (kill-buffer (current-buffer))
    (unless (one-window-p) (delete-window))))

;;; --- zoom toggle (Cmd+E) --------------------------------------------------
;; Zoom toggle (Cmd+E): the first press maximizes the selected window by
;; deleting the others (after stashing the prior layout); the second
;; restores it.  `current-window-configuration' / `set-window-configuration'
;; capture and rebuild a whole frame's window tree, including point and
;; markers.
;;
;; The `(one-window-p)' guard on the zoom-in branch is load-bearing.
;; Without it, pressing Cmd+E when the frame already has a single window
;; would stash a *one*-window config and "delete" the (non-existent)
;; others.  Every later press would then restore that one-window config,
;; so the toggle could never bring the other panes back — symptom: "Cmd+E
;; zooms in once and then I can't zoom back out" (and, if the stashed
;; one-window config showed an eshell, "Cmd+E takes me to eshell").  A
;; typical way to hit this was to close a split with Cmd+W down to one
;; window and then tap Cmd+E.  The guard refuses to save in that state, so
;; the saved config always represents a real multi-pane layout and the
;; toggle can never get wedged.
(defvar me/zoom--saved-config nil
  "Window configuration captured by `me/toggle-zoom'.
Non-nil while the selected window is zoomed (maximized) within its frame.")

(defun me/toggle-zoom ()
  "Zoom the selected window to fill its frame, or restore the prior layout.
First press (from a multi-window layout) saves the current window
configuration and deletes the other windows; the next press restores it.
Does nothing when there is a single window and nothing is saved, so the
toggle can never get stuck restoring a one-window layout."
  (interactive)
  (cond
   (me/zoom--saved-config
    (let ((config me/zoom--saved-config))
      (setq me/zoom--saved-config nil)
      (set-window-configuration config)
      (message "Restored window layout.")))
   ((one-window-p)
    (message "Only one window; nothing to zoom."))
   (t
    (setq me/zoom--saved-config (current-window-configuration))
    (delete-other-windows)
    (message "Zoomed pane (Cmd+E again to restore)."))))

;;; --- keybindings ----------------------------------------------------------
;; In Meow's normal/insert/motion states, the keymap is built with
;; `suppress-keymap', which binds the catch-all [t] to `undefined' and
;; so swallows any key not explicitly bound IN that state keymap. A
;; global minor-mode or `global-map' binding never gets reached. So we
;; install the bindings directly into each Meow state keymap.
;;
;; Cmd+Opt+ijkl  →  directional split (and switch to the new window),
;;                   same inverted-T as focus movement
;;                   (i = up/above, k = down/below, j = left, l = right)
;; C-ijkl        →  move focus between windows, ergonomic inverted-T
;;                  (i = up, k = down, j = left, l = right).  Does NOT wrap:
;;                  a direction with no window in that direction is a no-op.
;; Cmd+W         →  close split, else kill buffer
;; Cmd+Shift+W   →  kill buffer, then close split (if others remain)
;; Cmd+E         →  zoom the active pane to fill the frame (toggle)

;; `C-i' is, by default, the same event as `TAB' (both are char 9), and the
;; physical Tab key arrives as `<tab>' which `function-key-map' translates to
;; 9.  To bind `C-i' for window movement without clobbering Tab/indentation,
;; translate the raw `C-i' event into its own symbol *before* that mapping,
;; via `input-decode-map' (applied at read time; `function-key-map' runs
;; later during lookup, so the Tab key is untouched).  The resulting event is
;; the symbol `C-i', bound below with the vector `[C-i]'.
(define-key input-decode-map [?\C-i] [C-i])

(with-eval-after-load 'meow-keymap
  (dolist (map (list meow-normal-state-keymap
                     meow-insert-state-keymap
                     meow-motion-state-keymap))
    (define-key map (kbd "s-M-i") #'me/split-above)
    (define-key map (kbd "s-M-k") #'me/split-below)
    (define-key map (kbd "s-M-j") #'me/split-left)
    (define-key map (kbd "s-M-l") #'me/split-right)
    (define-key map [C-i]         #'windmove-up)
    (define-key map (kbd "C-k")   #'windmove-down)
    (define-key map (kbd "C-j")   #'windmove-left)
    (define-key map (kbd "C-l")   #'windmove-right)
    (define-key map (kbd "s-w")   #'me/close-window-or-buffer)
    (define-key map (kbd "s-W")   #'me/kill-buffer-and-close-window)
    (define-key map (kbd "s-e")   #'me/toggle-zoom)))

;;; --- eshell: keep window-movement keys working ----------------------------
;; Eshell buffers run in meow insert state, whose keymap already carries the
;; C-ijkl bindings above.  In practice some interactive eshell sessions don't
;; see those bindings take effect (the prompt's input path can bypass meow's
;; emulation keymap), so mirror the bindings directly in `eshell-mode-map' as
;; a guarantee.  meow's higher-precedence keymap still wins when active, so
;; this is a no-op fallback there.  `eshell-mode-map' is defined in the
;; `esh-mode' feature (loaded when the first eshell buffer starts — *not* by
;; the `eshell' feature itself), hence the `with-eval-after-load'.
(with-eval-after-load 'esh-mode
  (define-key eshell-mode-map [C-i]         #'windmove-up)
  (define-key eshell-mode-map (kbd "C-k")   #'windmove-down)
  (define-key eshell-mode-map (kbd "C-j")   #'windmove-left)
  (define-key eshell-mode-map (kbd "C-l")   #'windmove-right))

(provide 'windows-setup)
