;;; terminal.el --- terminal emulator: ghostel as default -*- lexical-binding: t; -*-
;;;
;;; Ghostel is a terminal emulator for Emacs powered by libghostty-vt
;;; (the VT engine behind the Ghostty terminal). The native module
;;; auto-downloads on first use, so no toolchain or build step is needed
;;; (Emacs 28.1+ with dynamic module support required).
;;;
;;; Here ghostel is made the *default* terminal: the built-in `ansi-term'
;;; and `term' entry points are aliased to open a Ghostel buffer, and
;;; `SPC t' opens one from anywhere.

;; Ghostel + meow are installed by elpaca at runtime; neither is on
;; `load-path' during batch compilation, so tell the byte compiler about
;; the symbols this file references.
(declare-function ghostel               "ghostel")
(declare-function meow-leader-define-key "meow-helpers")
;; `meow-leader-define-key' lives in meow-helpers, which meow.el loads
;; *after* meow-keymap. Waiting on `meow-keymap' (as windows-setup.el does
;; for keymap *variables*) would fire before meow-helpers exists →
;; void-function. Wait for the top-level `meow' feature instead, which is
;; provided only after every sub-module (incl. meow-helpers) has loaded.

(defun cr/terminal ()
  "Open a Ghostel terminal buffer."
  (interactive)
  (ghostel))

(use-package ghostel
  :ensure t                              ; on MELPA; native module auto-downloads
  :commands ghostel)                     ; autoload on first use (light startup)

;;; --- make ghostel the default terminal ------------------------------------
;; `ansi-term' / `term' both prompt for a program by default; Ghostel picks
;; the shell from $SHELL on its own, so a zero-arg wrapper is enough.
;; Aliasing (rather than key remapping) means `M-x ansi-term' / `M-x term'
;; also open Ghostel, not just keys bound to them.
(defalias 'ansi-term #'cr/terminal)
(defalias 'term       #'cr/terminal)

;; SPC t opens a terminal from anywhere, in any meow state.
(with-eval-after-load 'meow
  (meow-leader-define-key '("t" . cr/terminal)))

(provide 'terminal)
