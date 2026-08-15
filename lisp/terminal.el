;;; terminal.el --- ghostel setup + eshell-as-default launcher -*- lexical-binding: t; -*-
;;;
;;; Ghostel is a terminal emulator for Emacs powered by libghostty-vt
;;; (the VT engine behind the Ghostty terminal). The native module
;;; auto-downloads on first use, so no toolchain or build step is needed
;;; (Emacs 28.1+ with dynamic module support required).
;;;
;;; Eshell is the primary shell: `SPC d d' opens it from anywhere, and the
;;; built-in `ansi-term' / `term' entry points are aliased to it too.
;;; Ghostel is reachable via `SPC d g' (plain shell); `SPC d p' opens
;;; the `vplay' video library browser (a native Emacs list buffer, see
;;; lisp/vplay.el) and the `abook' audiobook browser (lisp/abook.el). They are
;;; also used behind the scenes for full-screen TUI apps
;;; that misbehave in eshell — `ghostel-eshell-visual-command-mode'
;;; (enabled in eshell-conf.el) routes those to a fresh Ghostel buffer
;;; automatically.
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
(declare-function ghostel-send-string    "ghostel")
(declare-function ghostel-exec           "ghostel")
(declare-function ghostel--rebuild-semi-char-keymap "ghostel")
(declare-function meow-leader-define-key "meow-helpers")
(defvar ghostel-mode-hook)
(defvar ghostel-mode-map)
(defvar ghostel-keymap-exceptions)
(defvar ghostel-ignore-cursor-change)
(defvar ghostel-macos-login-shell)
(defvar ghostel-shell)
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
`ghostel', which is what forces a brand-new buffer.  The shell starts
in `~/code/example'.

`default-directory' is forced local so a TRAMP dir cannot leak in.
On macOS, `ghostel-macos-login-shell' is let-bound to nil: `/usr/bin/login
-flp' always cds to $HOME and would undo that cwd.  `ghostel-shell' is
`$SHELL -l' so we still get a login shell (zprofile/bash_profile)
without going through login(1).  See
`learnings/ghostel-macos-login-resets-cwd.md'."
  (interactive)
  (let* ((default-directory (expand-file-name "~/code/example/"))
         (ghostel-macos-login-shell nil)
         (ghostel-shell (list (or (getenv "SHELL") "/bin/bash") "-l")))
    (ghostel '(4))))

(defun me/eshell ()
  "Open a fresh Eshell buffer in the selected window.
Always creates a new session (never reuses an existing `*eshell*'
buffer), so each call gives an independent shell.  Passes the
non-numeric prefix arg through to `eshell', which makes it call
`generate-new-buffer' instead of reusing the default `*eshell*'.
`default-directory' is forced local so the shell always starts on
this machine even when the active buffer is remote (TRAMP)."
  (interactive)
  (let ((default-directory (expand-file-name "~/")))
    (eshell '(4))))

(defun me/ghostel-local-exec (buf-name program &optional args dir)
  "Open a fresh Ghostel buffer BUF-NAME and run PROGRAM with ARGS in it.
DIR (default `~/') is the working directory PROGRAM starts in; it is
always treated as a local path, overriding the selected buffer's
`default-directory' so a remote (TRAMP) dir can't leak into
`ghostel-exec' (which honors it via `start-file-process') and run
PROGRAM on the remote host.  Each call makes a brand-new buffer.

`let*' (not `let') is load-bearing: a plain `let' evaluates every init
form BEFORE any binding takes effect, so `generate-new-buffer' would
still see the old (remote) `default-directory' and the new buffer would
inherit it — at which point `ghostel-exec's `(file-remote-p
default-directory)' returns non-nil and it spawns the process via
TRAMP.  Symptom: invoking `SPC d m' from a Ghostel buffer that's
already an ET session to mainframe fails with \"Tramp failed to
connect\".  `let*' binds `default-directory' first, so the new buffer
inherits the local DIR instead.

Returns the new buffer (previously this returned `ghostel-exec's process
object); callers that need the buffer can use it."
  (let* ((default-directory (expand-file-name (or dir "~/")))
         (buf (generate-new-buffer buf-name)))
    (switch-to-buffer buf)
    (ghostel-exec buf program args)
    buf))

(defun me/ghostel-mainframe ()
  "Open a fresh Ghostel terminal buffer connected to the mainframe.
Runs Eternal Terminal (`et -p 00000 m`) and lands in `~/code/example`.

`et -c' types the command into the remote shell as if entered at
the prompt; `-e' (`--noexit') keeps the session open afterwards
instead of appending `; exit' (the default for `-c')."
  (interactive)
  (me/ghostel-local-exec "*mainframe*" "et"
                         '("-p" "00000"
                           "-c" "cd ~/code/example"
                           "-e"
                           "m")))

(defun me/ghostel-claude-notes ()
  "Open a fresh Ghostel buffer running Claude Code in the $NOTES_DIR vault.
Runs `claude --dangerously-skip-permissions' (the same as the `cld'
eshell alias) so it operates without per-action confirmation prompts.
The process starts in $NOTES_DIR so Claude's working directory is the
notes vault rather than the home dir.  Each call creates a brand-new
buffer named `*claude*<N>' (killed on exit via
`ghostel-kill-buffer-on-exit')."
  (interactive)
  (me/ghostel-local-exec "*claude*" "claude"
                          '("--dangerously-skip-permissions")
                          (file-name-as-directory
                           (or (getenv "NOTES_DIR") "~/n"))))

(defun me/ghostel-send-escape ()
  "Send a raw ESC (0x1B) to the terminal process in this ghostel buffer.
opencode and other TUIs need a literal ESC to cancel/close menus, but
in a ghostel buffer meow is in insert state so bare <escape> (and the
equivalent C-[) is intercepted to exit insert instead of reaching the
PTY.  This bypasses meow entirely."
  (interactive)
  (ghostel-send-string "\e"))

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
  :commands (ghostel ghostel-exec)        ; autoload on first use (light startup)
  :config
  ;; Let meow own the cursor shape (bar in insert, box in normal).  Ghostel's
  ;; render loop calls `ghostel--apply-cursor-style' on every redraw, which
  ;; would clobber `cursor-type' with whatever DECSCUSR shape the TUI app
  ;; requests (opencode always sends a block).  This defcustom makes that
  ;; function a no-op so meow's state-driven cursor sticks.
  (setq ghostel-ignore-cursor-change t)
  ;; Wire each new ghostel buffer: typing lives in meow insert / semi-char,
  ;; browsing scrollback in meow normal / emacs mode (read-only).  Starting
  ;; a meow selection auto-freezes the buffer via
  ;; `ghostel-mark-activation-input-mode', so copying is stable.
  (add-hook 'ghostel-mode-hook #'me/ghostel-meow-sync)
  ;; Line numbers (on globally via `global-display-line-numbers-mode')
  ;; are noise in a terminal buffer, so turn the buffer-local mode off.
  ;; No LOCAL arg: the hook must be added to the *global* value of
  ;; `ghostel-mode-hook' so it runs in every ghostel buffer.  A trailing
  ;; `nil t' here would attach it buffer-locally to whatever buffer is
  ;; current at init time (not a ghostel buffer), so it would never fire.
  (add-hook 'ghostel-mode-hook (lambda () (display-line-numbers-mode -1)))
  ;; C-; clears the visible screen (preserves scrollback).  Bound on the
  ;; base map so it is inherited by every input mode that parents it.
  (define-key ghostel-mode-map (kbd "C-;") #'ghostel-clear)
  ;; S-<escape> sends a raw ESC (0x1B) to the PTY.  Bare <escape> is
  ;; swallowed by meow's insert state, so this is the way to cancel/close
  ;; menus in TUIs like opencode.
  ;;
  ;; Ghostel's semi-char keymap (the active local map, a child of this
  ;; map) would normally bind S-<escape> to `ghostel--send-event', which
  ;; emits a Kitty CSI-u sequence (\e[27;3u) for a *modified* escape —
  ;; TUIs ignore that and only react to a raw 0x1B.  Listing S-<escape>
  ;; in `ghostel-keymap-exceptions' makes ghostel leave it unbound in the
  ;; semi-char map so it falls through to this parent binding, where
  ;; `me/ghostel-send-escape' sends a raw \e.  Rebuild the semi-char
  ;; keymap so the exception takes effect now (the defcustom's :set would
  ;; do this, but add-to-list does not).
  (add-to-list 'ghostel-keymap-exceptions "S-<escape>")
  (ghostel--rebuild-semi-char-keymap)
  (define-key ghostel-mode-map (kbd "S-<escape>") #'me/ghostel-send-escape))

;;; --- make eshell the default terminal ------------------------------------
;; `ansi-term' / `term' both prompt for a program by default; Eshell is
;; the desired default shell, so alias them straight to it.  Aliasing
;; (rather than key remapping) means `M-x ansi-term' / `M-x term' also
;; open Eshell, not just keys bound to them.
(defalias 'ansi-term #'eshell)
(defalias 'term       #'eshell)

;; SPC d is the terminal/shell dispatcher prefix (available from any
;; meow state):
;;   SPC d d — fresh Eshell (each call starts a new session)
;;   SPC d g — fresh local Ghostel terminal, cwd ~/code/example
;;   SPC d p — vplay video library browser (native Emacs list; see vplay.el)
;;   SPC d b — abook audiobook library browser (native Emacs list; abook.el)
;;   SPC d c — pod podcast library browser (native Emacs list; pod.el)
;;   SPC d m — fresh Ghostel ET session to mainframe, cwd ~/code/example
;;   SPC d e — queue a devsession (CouchDB + prompt buffer)
;;   SPC d j — attach to a running devsession (Ghostel + dtach)
;; TUI apps launched from Eshell are still routed to Ghostel via
;; `ghostel-eshell-visual-command-mode' (see eshell-conf.el).
(with-eval-after-load 'meow
  (meow-leader-define-key
   '("dd" . me/eshell)
   '("dg" . me/terminal)
   '("dp" . me/vplay)
   '("db" . me/abook)
   '("dc" . me/pod)
   '("dm" . me/ghostel-mainframe)
   ;; SPC i m — Claude Code in a Ghostel buffer, working dir $NOTES_DIR.
   ;; `i h' (browsel-gemini-send) is the other AI-dispatch key under this
   ;; prefix, so the LLM tools are grouped under SPC i.
   '("i m" . me/ghostel-claude-notes)))

(provide 'terminal)
