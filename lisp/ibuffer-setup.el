;;; ibuffer-setup.el --- IBuffer configuration -*- lexical-binding: t; -*-
;;;
;;; Ibuffer navigated dired-style: pinned to Meow MOTION state so ijkl
;;; are the navigation cluster (i/k = up/down the buffer list, l = open
;;; the buffer under point via `me/motion-enter-alist') while every
;;; marking/deletion key (m, d, x, u, ...) falls through to
;;; `ibuffer-mode-map' unchanged.  Mirrors how `dired-setup' / `vplay'
;;; layer ijkl navigation over a motion-state buffer.
;;;
;;; `ibuffer-mode' derives from `special-mode', so Meow's fallback
;;; `meow--mode-guess-state' *should* pick motion (no a-z key in
;;; `ibuffer-mode-map' is self-insert).  But the guess probes the live
;;; keymaps at buffer-entry time and is timing-sensitive: when it fires
;;; before `ibuffer-mode-map' is installed, every a-z key resolves to the
;;; global `self-insert-command', the guess returns NORMAL, and `m'
;;; (mark), `d' (mark-for-delete), `u' (unmark), ... are swallowed by
;;; `suppress-keymap' as `undefined' — they never reach
;;; `ibuffer-mode-map', so the marking/deletion keys appear dead.  Pinning
;;; ibuffer-mode to motion state deterministically skips the guess — the
;;; same approach used for `enlight-mode' / `me/vplay-mode' (and what
;;; `dired-mode' only gets by luck of its map being live when the guess
;;; runs).  Motion state's keymap is a sparse, NON-suppressed map, so only
;;; the explicitly-bound movement keys (i/k/j/l, from
;;; `meow-motion-state-keymap' in keybinds.el) are claimed; the rest reach
;;; `ibuffer-mode-map'.  See learnings/meow-state-keymaps-swallow-unbound-keys.md.
;;;
;;; The pin only fixes *entry*: nothing enforces the state afterwards, and
;;; any later flip to normal (ESC handling differs between meow versions;
;;; keypad exit restores whatever it recorded) leaves ibuffer's m/d/u/x
;;; dead until the state is switched back.  `me/ibuffer-force-motion' is
;;; the lock: after every command, an ibuffer buffer that is not in
;;; motion state is snapped back.  (Keypad sequences are safe — they don't
;;; change `meow--current-state', and beacon is exempt because it
;;; legitimately visits other buffers.)

;; `meow-mode-state-list' is a defcustom owned by the meow package
;; (installed by package.el at runtime, not on `load-path' during batch
;; compilation); forward-declare it for the byte-compiler and guard the
;; `add-to-list' on meow being loaded — the latter also makes load order
;; in init.el irrelevant.
(defvar meow-mode-state-list)
;; Defined in dired-setup.el (loaded before this file).  Forward-declare
;; for the byte-compiler.
(defvar me/motion-enter-alist)
(defvar me/motion-revert-alist)
(defvar meow--current-state)
(declare-function meow--switch-state "meow-util")
(declare-function ibuffer             "ibuffer")
(declare-function ibuffer-update      "ibuffer")
(declare-function ibuffer-visit-buffer "ibuffer")

(defvar me/ibuffer--last-buffer nil
  "Buffer current when `me/ibuffer-refresh-on-focus' last ran.
Used to detect transitions *into* `ibuffer-mode' so the focus
refresh fires once on entry, never while *Ibuffer* is already
selected (which would fight ibuffer's own mark/delete operations
and clobber marks mid-action).")

(defun me/ibuffer-refresh-on-focus ()
  "Refresh *Ibuffer* whenever it becomes the focused buffer.
`me/ibuffer' only refreshes the `SPC b i' entry path.  This covers
EVERY other way of landing in *Ibuffer* — `switch-to-buffer',
`next-buffer'/`previous-buffer', window selection,
`display-buffer', etc. — so the listing is current on focus no
matter how you got there.

Driven from `post-command-hook' (the same vehicle
`ibuffer-auto-mode' rides on): after each command we compare the
current buffer to the one seen last time and refresh exactly on
transition INTO `ibuffer-mode'.

This is deliberately NOT keyed on `buffer-list-update-hook' (nor
on `ibuffer-auto-mode', which keys on `frame-or-buffer-changed-p'):
`next-buffer'/`previous-buffer' land via the C primitive
`switch-to-next-buffer', which changes the window's buffer (and
`current-buffer') WITHOUT reordering the global buffer list, so
neither of those signals fires.  Comparing `current-buffer' across
`post-command-hook' catches every path, because every focus change
ends some command that leaves the focused buffer current.
`ibuffer-update' is wrapped in `ignore-errors' (matching
`ibuffer-auto-update-changed') so a transient update error can't
poison the command loop."
  (let ((buf (current-buffer)))
    (unless (eq buf me/ibuffer--last-buffer)
      (when (eq major-mode 'ibuffer-mode)
        (ignore-errors (ibuffer-update nil))))
    (setq me/ibuffer--last-buffer buf)))

(add-hook 'post-command-hook #'me/ibuffer-refresh-on-focus)

(defun me/ibuffer-force-motion ()
  "Snap the current ibuffer buffer back to meow motion state.
Lock complementing the `meow-mode-state-list' pin: the pin only picks
the state at buffer entry, and any later flip (to normal, insert or
beacon-in-ibuffer) leaves the marking/deletion keys swallowed.  Beacon
is exempt because meow legitimately applies beacon commands in other
buffers; keypad sequences never change `meow--current-state', so they
pass through untouched.  No-op when already in motion."
  (when (and (eq major-mode 'ibuffer-mode)
             (not (memq meow--current-state '(motion beacon))))
    (meow--switch-state 'motion)))

(add-hook 'post-command-hook #'me/ibuffer-force-motion)

(defun me/ibuffer ()
  "Open or switch to *Ibuffer*, ensuring a current listing.
`ibuffer' reuses an already-open *Ibuffer* buffer without
re-pulling the buffer list, so the listing can go stale.

This command is the `SPC b i' entry path.  `(ibuffer)' itself
populates the listing when it first switches in, and when
*Ibuffer* is already current there is no switch for that, so we
call `ibuffer-update' explicitly in that case.  Either way a fresh
listing is produced here directly (NOT via
`me/ibuffer-refresh-on-focus', which is why we arm
`me/ibuffer--last-buffer' at the end — the upcoming
`post-command-hook' refresh would otherwise fire a redundant
second update)."
  (interactive)
  (if (eq major-mode 'ibuffer-mode)
      ;; Already here: no switch ⇒ `(ibuffer)' wouldn't repopulate,
      ;; and the focus hook won't fire (no transition).  Refresh
      ;; explicitly so `SPC b i' always yields a current listing.
      (ibuffer-update nil)
    ;; Switching in: `(ibuffer)' itself populates the listing, so the
    ;; `post-command-hook' refresh that follows would be redundant.
    (ibuffer))
  ;; `me/ibuffer' has already produced a fresh listing (see above).
  ;; Arm the focus tracker so the `post-command-hook' refresh sees no
  ;; transition into ibuffer and skips its own update.
  (setq me/ibuffer--last-buffer (current-buffer)))

(with-eval-after-load 'meow
  (add-to-list 'meow-mode-state-list '(ibuffer-mode . motion))
  ;; Wire motion-state `l' to `me/ibuffer-visit' (sessions-setup.el) —
  ;; the same dired / vplay pattern (`l' = open the entry under point,
  ;; like dired's `l' -> `dired-find-file' and vplay's `l' ->
  ;; `me/vplay-open').  Without this entry `l' falls through to the
  ;; `meow-line' fallback, which does nothing useful in a buffer list.
  ;; `me/ibuffer-visit' keeps buffers in their workspace: on a buffer
  ;; line it switches to that buffer's workspace (splits restored), on
  ;; a group heading it switches to that workspace.  `j' is left on its
  ;; `meow-left' fallback: ibuffer has no "parent directory" concept,
  ;; so there is no analogue to dired's / vplay's `j' = up.
  (add-to-list 'me/motion-enter-alist
               '(ibuffer-mode . me/ibuffer-visit))
  ;; Reclaim motion-state `g' for ibuffer's refresh command.  The global
  ;; motion map binds `g' -> `me/motion-revert' (keybinds.el), which
  ;; dispatches via `me/motion-revert-alist'; register ibuffer's own
  ;; `ibuffer-update' so `g' refreshes the buffer list instead of running
  ;; the generic `meow-cancel-selection' fallback.
  (add-to-list 'me/motion-revert-alist
               '(ibuffer-mode . ibuffer-update)))

(provide 'ibuffer-setup)
;;; ibuffer-setup.el ends here
