;;; ibuffer-setup.el --- IBuffer configuration -*- lexical-binding: t; -*-
;;;
;;; Pins `ibuffer-mode' to Meow MOTION state so the ijkl movement keys
;;; work while every other key falls through to `ibuffer-mode-map'.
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

;; `meow-mode-state-list' is a defcustom owned by the meow package
;; (installed by package.el at runtime, not on `load-path' during batch
;; compilation); forward-declare it for the byte-compiler and guard the
;; `add-to-list' on meow being loaded — the latter also makes load order
;; in init.el irrelevant.
(defvar meow-mode-state-list)
;; Defined in dired-setup.el (loaded before this file).  Forward-declare
;; for the byte-compiler.
(defvar me/motion-revert-alist)
(declare-function ibuffer        "ibuffer")
(declare-function ibuffer-update "ibuffer")

(defun me/ibuffer ()
  "Open or switch to *Ibuffer*, then refresh its listing.
`ibuffer' reuses an already-open *Ibuffer* buffer without
re-pulling the buffer list, so re-entering it via `SPC b i' shows
stale data.  This always calls `ibuffer-update' after switching
so the listing is current on every visit."
  (interactive)
  (ibuffer)
  (when (get-buffer "*Ibuffer*")
    (with-current-buffer "*Ibuffer*"
      (ibuffer-update nil))))

(with-eval-after-load 'meow
  (add-to-list 'meow-mode-state-list '(ibuffer-mode . motion))
  ;; Reclaim motion-state `g' for ibuffer's refresh command.  The global
  ;; motion map binds `g' -> `me/motion-revert' (keybinds.el), which
  ;; dispatches via `me/motion-revert-alist'; register ibuffer's own
  ;; `ibuffer-update' so `g' refreshes the buffer list instead of running
  ;; the generic `meow-cancel-selection' fallback.
  (add-to-list 'me/motion-revert-alist
               '(ibuffer-mode . ibuffer-update)))

(provide 'ibuffer-setup)
;;; ibuffer-setup.el ends here
