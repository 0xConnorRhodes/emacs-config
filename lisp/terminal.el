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
;;;
;;; Ghostel's input modes are synced to meow states (mirrors the
;;; meow--setup-eat-eshell shim in meow-shims.el): meow insert →
;;; ghostel semi-char (type to the shell; C-x/M-x still reach Emacs);
;;; meow normal → ghostel emacs mode (read-only buffer for browsing and
;;; copying scrollback — starting a meow selection auto-freezes it via
;;; `ghostel-mark-activation-input-mode').

;; Ghostel + meow are installed by package.el at runtime; neither is on
;; `load-path' during batch compilation, so tell the byte compiler about
;; the symbols this file references.
(declare-function ghostel               "ghostel")
(declare-function ghostel-clear         "ghostel")
(declare-function ghostel-semi-char-mode "ghostel")
(declare-function ghostel-emacs-mode     "ghostel")
(declare-function meow-leader-define-key "meow-helpers")
(defvar ghostel-mode-hook)
(defvar ghostel-mode-map)
(defvar meow-insert-enter-hook)
(defvar meow-insert-exit-hook)
(defvar meow-mode-state-list)
;; `meow-leader-define-key' lives in meow-helpers, which meow.el loads
;; *after* meow-keymap. Waiting on `meow-keymap' (as windows-setup.el does
;; for keymap *variables*) would fire before meow-helpers exists →
;; void-function. Wait for the top-level `meow' feature instead, which is
;; provided only after every sub-module (incl. meow-helpers) has loaded.

(defun me/terminal ()
  "Open a fresh Ghostel terminal buffer in the selected window.
Always creates a new shell (never reuses an existing ghostel buffer),
so each call — including from a freshly split window — gives an
independent terminal.  Passes the non-numeric prefix arg through to
`ghostel', which is what forces a brand-new buffer."
  (interactive)
  (ghostel '(4)))

(defun me/ghostel-meow-sync ()
  "Bind ghostel input modes to meow states in a ghostel buffer.
meow-insert-enter → `ghostel-semi-char-mode' (type to the shell);
meow-insert-exit  → `ghostel-emacs-mode' (read-only: browse/copy
scrollback).  The initial insert state is set via `meow-mode-state-list'.
Modeled on the meow--setup-eat-eshell shim in meow-shims.el."
  (add-hook 'meow-insert-enter-hook #'ghostel-semi-char-mode nil t)
  (add-hook 'meow-insert-exit-hook  #'ghostel-emacs-mode nil t))

;; Start new ghostel buffers in meow insert (keys go straight to the
;; shell).  meow's own buffer init (`meow--enable') calls
;; `meow--mode-get-state', which consults this alist — forcing the state
;; in the hook instead gets reset by `meow--enable'.
(with-eval-after-load 'meow
  (add-to-list 'meow-mode-state-list '(ghostel-mode . insert)))

(use-package ghostel
  :ensure t                              ; on MELPA; native module auto-downloads
  :commands ghostel                      ; autoload on first use (light startup)
  :config
  ;; Wire each new ghostel buffer: typing lives in meow insert / semi-char,
  ;; browsing scrollback in meow normal / emacs mode (read-only).  Starting
  ;; a meow selection auto-freezes the buffer via
  ;; `ghostel-mark-activation-input-mode', so copying is stable.
  (add-hook 'ghostel-mode-hook #'me/ghostel-meow-sync)
  ;; C-; clears the visible screen (preserves scrollback).  Bound on the
  ;; base map so it is inherited by every input mode that parents it.
  (define-key ghostel-mode-map (kbd "C-;") #'ghostel-clear))

;;; --- make ghostel the default terminal ------------------------------------
;; `ansi-term' / `term' both prompt for a program by default; Ghostel picks
;; the shell from $SHELL on its own, so a zero-arg wrapper is enough.
;; Aliasing (rather than key remapping) means `M-x ansi-term' / `M-x term'
;; also open Ghostel, not just keys bound to them.
(defalias 'ansi-term #'me/terminal)
(defalias 'term       #'me/terminal)

;; SPC t opens a terminal from anywhere, in any meow state.
(with-eval-after-load 'meow
  (meow-leader-define-key '("t" . me/terminal)))

(provide 'terminal)
