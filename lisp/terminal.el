;;; terminal.el --- ghostel setup + eshell-as-default launcher -*- lexical-binding: t; -*-
;;;
;;; Ghostel is a terminal emulator for Emacs powered by libghostty-vt
;;; (the VT engine behind the Ghostty terminal). The native module
;;; auto-downloads on first use, so no toolchain or build step is needed
;;; (Emacs 28.1+ with dynamic module support required).
;;;
;;; Eshell is the primary shell: `SPC d d' opens it from anywhere, and the
;;; built-in `ansi-term' / `term' entry points are aliased to it too.
;;; Ghostel is reachable via `SPC d g' (plain shell) and `SPC d p' (vplay
;;; video TUI). It is also used behind the scenes for full-screen TUI apps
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
(defvar meow-insert-enter-hook)
(defvar meow-insert-exit-hook)
(defvar meow-mode-state-list)
;; `ghostel--pid' (buffer-local) is the OS pid of a ghostel terminal's
;; child process; `me/vplay--auto-lock' polls it for an mpv child.
(defvar ghostel--pid)
;; `me/locked-mode' (the buffer-local lock flag + its minor-mode command)
;; lives in locked-mode.el, which init.el requires AFTER this file — so
;; declare both for a clean byte-compile (they exist at runtime).
(defvar me/locked-mode)
(declare-function me/locked-mode "locked-mode")
;; `meow-insert-mode' restores the vplay buffer to its pre-lock typing
;; state after an auto-unlock (declared, not required-at-load).
(declare-function meow-insert-mode "meow-core")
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
`ghostel', which is what forces a brand-new buffer.  `default-directory'
is forced local so the shell always starts on this machine even when
the active buffer is remote (TRAMP)."
  (interactive)
  (let ((default-directory (expand-file-name "~/")))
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
object); `me/ghostel-vplay' uses it to attach buffer-local auto-lock state."
  (let* ((default-directory (expand-file-name (or dir "~/")))
         (buf (generate-new-buffer buf-name)))
    (switch-to-buffer buf)
    (ghostel-exec buf program args)
    buf))

(defun me/ghostel-vplay ()
  "Open a fresh Ghostel terminal buffer running `vplay'.
Each call creates a brand-new buffer (named `*vplay*<N>'), so multiple
vplay instances can run side by side.  The buffer is killed when vplay
exits (`ghostel-kill-buffer-on-exit' defaults to t) so it doesn't
linger on a `[Process exited]' screen.

The buffer is marked for mpv auto-locking (see `me/vplay--setup-auto-lock'):
while an mpv child is playing it is sealed exactly as if you had pressed
`s-l' (`me/locked-mode'), and released again when mpv exits — so stray
keystrokes never reach the player yet the TUI stays interactive between
videos.  A manual `s-l' during playback is respected: the timer will not
fight you (see `me/vplay--auto-lock-tick')."
  (interactive)
  (let ((buf (me/ghostel-local-exec "*vplay*" "vplay")))
    (when (bufferp buf)
      (with-current-buffer buf
        (me/vplay--setup-auto-lock)))))

;;; --- vplay mpv auto-lock -------------------------------------------------
;; vplay runs as the direct child of a ghostel PTY; when you pick a video it
;; `self.suspend()'s its Textual UI and `subprocess.Popen's mpv as ITS child,
;; so mpv renders into the SAME ghostel buffer (there is no separate "mpv
;; buffer" — the vplay buffer simply becomes the player).  We want that buffer
;; to auto-lock for the duration of playback, mirroring `s-l'.
;;
;; There is no ghostel hook for "the terminal child forked mpv": vplay is
;; launched via `ghostel-exec' with shell integration OFF, so the OSC 133
;; command hooks (`ghostel-command-start/finish-functions') never fire, and
;; mpv isn't a new ghostel process.  So we poll: a low-frequency timer watches
;; the vplay buffer's `ghostel--pid' for an mpv child via `pgrep' and toggles
;; the lock.  vplay isn't packaged in nix (per-host `uv tool' install, absent
;; on mainframe), so an emacs-only solution is also the only one with a
;; consistent deploy path (forge emacs/ → live via the out-of-store symlink).
;;
;; The timer self-cancels once no auto-lock buffer remains, and respects a
;; manual `s-l' override: unlock mid-playback and it leaves you alone until
;; mpv exits; it also never unlocks a buffer you locked yourself.

(defvar-local me/vplay--auto-lock nil
  "Non-nil on a ghostel buffer that should auto-lock while mpv plays.
Set buffer-locally by `me/vplay--setup-auto-lock'; the poll timer
`me/vplay--auto-lock-tick' only acts on buffers with this flag.
Survives ghostel's title-driven buffer renames (it is buffer-local,
not name-based).")

(defvar-local me/vplay--auto-locked nil
  "Non-nil while the auto-lock timer itself currently holds the lock.
Distinguishes a timer-driven lock from a manual `s-l': if you unlock
during playback (`me/locked-mode' off but this flag still set) the tick
treats it as an override and will not re-lock, clearing the flag once
mpv exits.  Likewise the tick never unlocks a buffer it did not lock
(manual lock with this flag nil).")

(defvar me/vplay--auto-lock-timer nil
  "Repeating timer driving `me/vplay--auto-lock-tick'.
Nil while no auto-lock buffer is alive (it self-cancels).")

(defvar me/vplay-auto-lock-interval 0.5
  "Seconds between mpv-child checks for a live vplay buffer.
0.5 s keeps the lock near-instant on mpv start while costing ~one
`pgrep' per tick (the timer only runs while a vplay buffer is alive).
Set before launching vplay; the interval is read at timer creation.")

(defun me/vplay--setup-auto-lock ()
  "Mark the current buffer for mpv auto-locking and start the poll timer.
Called by `me/ghostel-vplay' in the freshly created vplay buffer."
  (setq me/vplay--auto-lock t)
  (setq me/vplay--auto-locked nil)
  ;; Drop our flags when the buffer dies so the self-cancel check never
  ;; sees a stale opt-in (ghostel kills the buffer on vplay exit).
  (add-hook 'kill-buffer-hook #'me/vplay--auto-lock-cleanup nil t)
  (unless me/vplay--auto-lock-timer
    (setq me/vplay--auto-lock-timer
          (run-at-time nil me/vplay-auto-lock-interval
                       #'me/vplay--auto-lock-tick))))

(defun me/vplay--auto-lock-cleanup ()
  "Drop this buffer's auto-lock flags (buffer-local `kill-buffer-hook')."
  (setq me/vplay--auto-lock nil
        me/vplay--auto-locked nil))

(defun me/vplay--mpv-child-p (pid)
  "Return non-nil if PID has a live child process named exactly \"mpv\".
mpv is vplay's direct child (`subprocess.Popen' under Textual
`self.suspend'), so `pgrep -P PID -x mpv' is an exact playback signal.
Returns nil when `pgrep' is unavailable, so the feature degrades to a
no-op instead of erroring every tick on a host without it."
  (and (integerp pid)
       (executable-find "pgrep")
       (eq 0 (call-process "pgrep" nil nil nil
                           "-P" (number-to-string pid) "-x" "mpv"))))

(defun me/vplay--auto-lock-tick ()
  "Poll every auto-lock vplay buffer: lock while mpv runs, unlock on exit.
See `me/vplay--auto-lock' for the override semantics.  Self-cancels
`me/vplay--auto-lock-timer' once no live buffer is opted in.  On a
timer-driven unlock the buffer is returned to meow INSERT (its pre-lock
state) so the vplay TUI is immediately interactive again."
  (let ((any nil))
    (dolist (buf (buffer-list))
      (when (buffer-live-p buf)
        (with-current-buffer buf
          (when (bound-and-true-p me/vplay--auto-lock)
            (setq any t)
            (let ((mpv (me/vplay--mpv-child-p
                        (bound-and-true-p ghostel--pid))))
              (cond
               ;; mpv just started and we don't manage it yet: seal it.
               ((and mpv (not me/locked-mode)
                     (not me/vplay--auto-locked))
                (me/locked-mode 1)
                (setq me/vplay--auto-locked t))
               ;; mpv exited and we hold the lock: hand control back, and
               ;; restore the insert/semi-char typing state we displaced.
               ((and (not mpv) me/locked-mode me/vplay--auto-locked)
                (me/locked-mode -1)
                (setq me/vplay--auto-locked nil)
                (when (and (fboundp 'meow-insert-mode)
                           (bound-and-true-p meow-mode))
                  (meow-insert-mode 1)))
               ;; mpv exited after a manual mid-playback unlock: just drop
               ;; our flag, never touch the lock or state ourselves.
               ((and (not mpv) me/vplay--auto-locked)
                (setq me/vplay--auto-locked nil))))))))
    (unless any
      (when (timerp me/vplay--auto-lock-timer)
        (cancel-timer me/vplay--auto-lock-timer))
      (setq me/vplay--auto-lock-timer nil))))

(defun me/ghostel-abookplay ()
  "Open a fresh Ghostel terminal buffer running `abookplay'.
Mirrors `me/ghostel-vplay' but for audiobooks — mpv runs with
--no-video so playback stays in the terminal without a window."
  (interactive)
  (me/ghostel-local-exec "*abookplay*" "abookplay"))

(defun me/ghostel-mainframe ()
  "Open a fresh Ghostel terminal buffer connected to the mainframe.
Runs an eternal terminal connection via `et -p 00000 m`."
  (interactive)
  (me/ghostel-local-exec "*mainframe*" "et" '("-p" "00000" "m")))

(defun me/ghostel-claude-notes ()
  "Open a fresh Ghostel buffer running Claude Code in the ~/notes vault.
Runs `claude --dangerously-skip-permissions' (the same as the `cld'
eshell alias) so it operates without per-action confirmation prompts.
The process starts in ~/notes so Claude's working directory is the
notes vault rather than the home dir.  Each call creates a brand-new
buffer named `*claude*<N>' (killed on exit via
`ghostel-kill-buffer-on-exit')."
  (interactive)
  (me/ghostel-local-exec "*claude*" "claude"
                          '("--dangerously-skip-permissions")
                          "~/notes/"))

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
;;   SPC d g — fresh Ghostel terminal (plain shell)
;;   SPC d p — fresh Ghostel terminal running vplay (video TUI)
;;   SPC d b — fresh Ghostel terminal running abookplay (audiobook TUI)
;;   SPC d m — fresh Ghostel terminal connected to the mainframe (et -p 00000 m)
;;   SPC d s — dvs TUI (devsession supervisor)         [devsession.el]
;;   SPC d e — dispatch a new devsession                [devsession.el]
;; TUI apps launched from Eshell are still routed to Ghostel via
;; `ghostel-eshell-visual-command-mode' (see eshell-conf.el).
(with-eval-after-load 'meow
  (meow-leader-define-key
   '("dd" . me/eshell)
   '("dg" . me/terminal)
   '("dp" . me/ghostel-vplay)
   '("db" . me/ghostel-abookplay)
   '("dm" . me/ghostel-mainframe)
   ;; SPC i m — Claude Code in a Ghostel buffer, working dir ~/notes.
   ;; `i h' (browsel-gemini-send) is the other AI-dispatch key under this
   ;; prefix, so the LLM tools are grouped under SPC i.
   '("i m" . me/ghostel-claude-notes)))

(provide 'terminal)
