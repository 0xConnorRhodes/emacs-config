;;; dired-setup.el --- Dired file manager -*- lexical-binding: t; -*-
;;;
;;; Dired configuration: listing switches, yazi/ranger-style ijkl
;;; motion (l = descend/open, j = parent dir), and an Eshell-aware `q'
;;; that returns to the launching Eshell cd'd to Dired's final directory.

;; Tell the byte/native compiler about meow / eshell functions without
;; requiring them at compile time (they are installed by package.el at
;; runtime, not on `load-path' during batch compilation).
(declare-function meow-line  "meow-command")
(declare-function meow-left  "meow-command")
(declare-function meow-cancel-selection "meow-command")
(declare-function meow-mark-symbol "meow-command")
(declare-function dired-find-file     "dired")
(declare-function dired-up-directory  "dired")
(declare-function dired-noselect      "dired")
(declare-function eshell/cd           "eshell" (&optional arg))
(declare-function eshell-send-input   "esh-mode" (&optional use-last-command-diff proc))
(defvar dired-mode-map)

;;; --- GNU ls on macOS -------------------------------------------------------
;; The recommended `dired-listing-switches' use GNU coreutils long
;; options (--group-directories-first, --human-readable, --no-group) that
;; BSD ls (the macOS default) rejects.  If `gls' is on PATH (Homebrew
;; `coreutils' or nix), point `insert-directory-program' at it and use the
;; full GNU switch set; otherwise fall back to plain `-Al' so listing still
;; works on a stock macOS Emacs.
(defvar me/gls-available (executable-find "gls")
  "Non-nil when GNU ls (`gls') is on PATH.")

(when me/gls-available
  (setq insert-directory-program "gls"))

;;; --- display tweaks --------------------------------------------------------
;; Abbreviate the user's home directory as `~' in directory names shown by
;; Dired (and anywhere else `directory-abbrev-alist' is consulted).  The
;; regexp matches the literal expanded home path so it works regardless of
;; platform (macOS `/Users/<user>', Linux `/home/<user>', etc.).
(setq directory-abbrev-alist
      `((,(concat "\\`" (regexp-quote (expand-file-name "~"))) . "~")))

;;; --- Dired (built-in) ------------------------------------------------------
;; `dired' is a built-in feature, so :custom / :config apply immediately.
(use-package dired
  :ensure nil
  :custom
  (dired-listing-switches
   (if me/gls-available
       "-l --almost-all --human-readable --group-directories-first --no-group"
     "-Al"))
  ;; Reuse a single Dired buffer instead of stacking one per directory.
  (dired-kill-when-opening-new-dired-buffer t)
  ;; Suppress the "used / available" free-space line in Dired buffers.
  (dired-free-space nil)
  ;; Pre-fill the destination prompt of `C'/`R' etc. with the directory of
  ;; another visible Dired buffer (two-pane workflow: mark -> R -> RET).
  (dired-dwim-target t)
  ;; Hide permissions/owner/size/date columns by default, showing only
  ;; filenames — the same state `(` (`dired-hide-details-mode') toggles.
  :hook (dired-mode . dired-hide-details-mode)
  :config
  ;; `dired-find-alternate-file' is disabled by default; enable it so a
  ;; directory can be opened in-place.
  (put 'dired-find-alternate-file 'disabled nil))

;;; --- ijkl motion dispatchers (yazi/ranger-style) --------------------------
;; Motion-state buffers (dired, vplay, enlight, ...) share a single
;; `meow-motion-state-keymap' (bound in keybinds.el) whose `i'/`k' do
;; up/down via `meow-prev'/`meow-next'.  `l' (descend/open) and `j' (parent
;; dir) route through `me/motion-enter'/`me/motion-up' below, which dispatch
;; on the current major mode via `me/motion-enter-alist'/`me/motion-up-alist'.
;; Each motion-state mode registers its own descend/parent command there;
;; unregistered modes fall back to `meow-line'/`meow-left' so help/proced/...
;; still get cursor motion.
;;
;; Why these live in the motion-state keymap and not the mode's local map:
;; `meow-motion-state-keymap' is in `emulation-mode-map-alists', which has
;; higher precedence than `current-local-map', so an explicit `j'/`l' binding
;; there wins over anything in `dired-mode-map' / `me/vplay-mode-map'.
;; (Motion state is a sparse, NON-suppressed map: only its explicitly-bound
;; keys — `i'/`k'/`j'/`l'/`W'/... — are claimed; the rest fall through to the
;; local map.  See learnings/meow-state-keymaps-swallow-unbound-keys.md.)

(defvar me/motion-enter-alist
  '((dired-mode . dired-find-file))
  "Alist mapping major-mode symbols to their motion-state `l' command.
`l' is bound in `meow-motion-state-keymap' (keybinds.el) and dispatches
through `me/motion-enter'; the command for the current mode (matched
via `derived-mode-p') is called interactively.  Unregistered modes fall
back to `meow-line'.  Lets any motion-state mode (dired, vplay, ...)
claim the `l' descend/open key without editing this file.")

(defvar me/motion-up-alist
  '((dired-mode . dired-up-directory))
  "Alist mapping major-mode symbols to their motion-state `j' command.
See `me/motion-enter-alist' for the matching rules; unregistered modes
fall back to `meow-left'.")

(defun me/motion--lookup (alist)
  "Return the command in ALIST for the current major mode, or nil.
ALIST entries are (MAJOR-MODE-SYMBOL . COMMAND); the first entry whose
car satisfies `derived-mode-p' wins."
  (catch 'found
    (dolist (entry alist)
      (when (derived-mode-p (car entry))
        (throw 'found (cdr entry))))))

(defun me/motion-enter ()
  "Open/descend the entry under point — Meow motion-state `l'.
Dispatches on `me/motion-enter-alist' (derived-mode match); falls back
to `meow-line' in unregistered motion-state modes."
  (interactive)
  (call-interactively
   (or (me/motion--lookup me/motion-enter-alist) #'meow-line)))

(defun me/motion-up ()
  "Go to parent directory — Meow motion-state `j'.
Dispatches on `me/motion-up-alist' (derived-mode match); falls back to
`meow-left' in unregistered motion-state modes."
  (interactive)
  (call-interactively
   (or (me/motion--lookup me/motion-up-alist) #'meow-left)))

(defvar me/motion-revert-alist nil
  "Alist mapping major-mode symbols to their motion-state `g' command.
`g' is bound in `meow-motion-state-keymap' (keybinds.el) and dispatches
through `me/motion-revert'; the command for the current mode (matched
via `derived-mode-p') is called interactively.  Unregistered modes fall
back to `meow-cancel-selection' (the previous global `g' binding).  Lets
a motion-state mode reclaim `g' for its refresh/revert command — e.g.
ibuffer-mode -> `ibuffer-update' — without giving up `g' globally.
Register an entry from the mode's own setup file, like
`me/motion-enter-alist' (see vplay.el).")

(defun me/motion-revert ()
  "Refresh/revert the current view — Meow motion-state `g'.
Dispatches on `me/motion-revert-alist' (derived-mode match); falls back
to `meow-cancel-selection' in unregistered motion-state modes, so the
previous global `g' behavior is preserved outside registered modes."
  (interactive)
  (call-interactively
   (or (me/motion--lookup me/motion-revert-alist) #'meow-cancel-selection)))

(defvar me/motion-mark-alist nil
  "Alist mapping major-mode symbols to their motion-state `M' command.
`M' is bound in `meow-motion-state-keymap' (keybinds.el) and dispatches
through `me/motion-mark'; the command for the current mode (matched
via `derived-mode-p') is called interactively.  Unregistered modes fall
back to `meow-mark-symbol' (the previous global `M' binding).  Lets a
motion-state mode reclaim `M' for multi-select — e.g. pod-mode marks
library rows — without giving up `M' globally.
Register an entry from the mode's own setup file, like
`me/motion-enter-alist' (see pod2.el).")

(defun me/motion-mark ()
  "Mark the entry under point — Meow motion-state `M'.
Dispatches on `me/motion-mark-alist' (derived-mode match); falls back
to `meow-mark-symbol' in unregistered motion-state modes, so the
previous global `M' behavior is preserved outside registered modes."
  (interactive)
  (call-interactively
   (or (me/motion--lookup me/motion-mark-alist) #'meow-mark-symbol)))

;;; --- return to Eshell on `q' ----------------------------------------------
;; When Dired is launched from an Eshell buffer (e.g. via the `d' alias ->
;; `dired .'), `q' should pop back to that Eshell — cd'd to wherever Dired
;; ended up — instead of just closing the buffer.  Every Dired entry point
;; funnels through `dired-noselect', so an :around advice there captures
;; the originating Eshell buffer before Dired takes over the window, then
;; stamps it into the buffer Dired returns (whether newly created or
;; reused via `dired-kill-when-opening-new-dired-buffer').
;;
;; When the current buffer is an Eshell buffer, it is the origin.  When the
;; current buffer is itself a Dired buffer (descend / parent navigation),
;; the origin is *inherited* so the return link survives moving between
;; directories.  Pressing `q' then quits the Dired window, focuses the
;; Eshell buffer, and cd's it to Dired's final directory.  When Dired
;; wasn't opened from Eshell, `q' behaves like a plain `quit-window'.
(defvar-local me/dired-eshell-return nil
  "Eshell buffer to return to on `q', or nil for the default quit.
Set by `me/dired-noselect-remember-eshell' when Dired is launched
from an Eshell buffer, and inherited across intra-Dired navigation.")

(defun me/dired-noselect-remember-eshell (orig-fn &rest args)
  "Remember the Eshell buffer Dired was launched from, if any.
ORIG-FN is the real `dired-noselect'; ARGS are its arguments.
Captures the origin *before* calling ORIG-FN (so `current-buffer' is
still the caller's), then stamps it into the buffer ORIG-FN returns."
  (let* ((origin (cond
                  ((derived-mode-p 'eshell-mode) (current-buffer))
                  ((and (derived-mode-p 'dired-mode)
                        (buffer-live-p me/dired-eshell-return))
                   me/dired-eshell-return)))
         (buf (apply orig-fn args)))
    (when (and origin (buffer-live-p buf))
      (with-current-buffer buf
        (setq me/dired-eshell-return origin)))
    buf))

(advice-add 'dired-noselect :around #'me/dired-noselect-remember-eshell)

(defun me/dired-quit ()
  "Quit Dired, returning to the launching Eshell buffer when one is set.
If `me/dired-eshell-return' names a live Eshell buffer, quit the Dired
window, focus that Eshell, and `eshell/cd' it to Dired's current
directory — so `q' acts as \"accept this directory and go back to the
shell\".  Otherwise behave exactly like the default `q' (`quit-window')."
  (interactive)
  (let ((eshell-buf (and (buffer-live-p me/dired-eshell-return)
                         me/dired-eshell-return))
        (dir default-directory))
    (if (and eshell-buf (file-directory-p dir))
        (progn
          (quit-window)
          (when (buffer-live-p eshell-buf)
            (if (get-buffer-window eshell-buf)
                (select-window (get-buffer-window eshell-buf))
              (switch-to-buffer eshell-buf))
            (with-current-buffer eshell-buf
              ;; cd via eshell's own command pipeline so the prompt,
              ;; history, and all markers are handled correctly.  Calling
              ;; `eshell/cd' directly works but leaves the old prompt text
              ;; in the buffer; `eshell-emit-prompt' after a manual delete
              ;; is fragile (marker/narrowing interactions).  Simulating
              ;; user input goes through the normal flow and emits a clean
              ;; new prompt on its own line.
              (goto-char (point-max))
              (insert (format "cd \"%s\"" (expand-file-name dir)))
              (eshell-send-input))
            (message "Eshell: %s" dir)))
      (quit-window))))

;;; --- keybindings -----------------------------------------------------------
;; `q' is rebound in `dired-mode-map' so it returns to the launching
;; Eshell (see `me/dired-quit').  The ijkl motion keys (i/k/j/l) are bound
;; in `meow-motion-state-keymap' from keybinds.el and dispatch through
;; `me/motion-enter'/`me/motion-up' (consulting `me/motion-enter-alist' /
;; `me/motion-up-alist'); they are intentionally NOT repeated here since
;; Meow's motion-state keymap has higher precedence.
(with-eval-after-load 'dired
  (define-key dired-mode-map (kbd "q") #'me/dired-quit))

(provide 'dired-setup)
;;; dired-setup.el ends here
