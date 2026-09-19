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
;;; `SPC d s' opens *this buffer's* directory in the other shell —
;;; Eshell from a Ghostel buffer and vice versa, local or remote
;;; (see `me/shell-swap' → `me/eshell-here' / `me/ghostel-here').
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

(defgroup me/terminal nil
  "Personal terminal / ghostel settings."
  :group 'tools)

(defcustom me/ghostel-et-hosts '("m")
  "Remote hosts `me/ghostel-here' reaches via Eternal Terminal.
A remote (TRAMP) `default-directory' whose host is in this list opens
a Ghostel buffer running `et -p PORT -e HOST' — the `SPC d m'
transport — instead of spawning the shell over TRAMP.  Entries must
be `et' targets (and ssh aliases) reachable from this machine."
  :type '(repeat string)
  :group 'me/terminal)

(defcustom me/ghostel-et-port "00000"
  "`-p' port passed to `et' by `me/ghostel-et' / `me/ghostel-mainframe'."
  :type 'string
  :group 'me/terminal)

;;; --- remote `e': open files in this Emacs from an ET session ----------
;; Typing `e file.txt' in a `SPC d m' Ghostel session should behave like
;; `e' in Eshell: the file opens as a TRAMP buffer in this Emacs.  The
;; shell on the remote host can't reach into this Emacs directly, so the
;; pieces are:
;;
;;   * this Emacs runs a TCP server (below) on loopback;
;;   * `me/ghostel-ensure-tunnel' (called by `me/ghostel-et') keeps a
;;     dedicated `et -N -r' child connection up — the listener opens on
;;     the REMOTE loopback, forwarded back to this machine's loopback.
;;     ET (not ssh -R) because ET sessions survive lid closes; et's
;;     fragile `-r' is fenced: `SPC d m' only runs a cheap ssh `ss'
;;     bind-check and spawns onto a free port — hands off when bound
;;     (a live tunnel serves; `-r' onto etserver's own listener aborts
;;     it).  Verification/repair is deferred to an async health check
;;     (`me/ghostel--check-tunnel-health') that runs while this Emacs
;;     is idle.  ASYNC IS LOAD-BEARING: the probe's emacsclient
;;     round-trip is answered by THIS Emacs, so a synchronous probe
;;     (call-process ssh) blocks the very event loop that must answer
;;     it and can never report `up'.
;;   * it also pushes the TCP server file to the remote
;;     (`~/.emacs-server-remote'), which remote emacsclient uses to
;;     authenticate (contents: `127.0.0.1:PORT PID\nAUTH-KEY' — valid
;;     verbatim because both ends use the same port);
;;   * the remote `e' shell function (hosts/mainframe/home.nix .bashrc)
;;     rewrites args to `/ssh:m:...' and calls
;;     `emacsclient -n -f ~/.emacs-server-remote'.
;;
;; Plain `emacsclient' on this machine still works after the switch to
;; TCP: with no explicit socket/server file it tries the unix socket,
;; then falls back to the implicit server file in `server-auth-dir'
;; (lib-src/emacsclient.c).  The server binds loopback only, so it is
;; reachable from the LAN only through the ET tunnel.
(require 'server)

(defcustom me/ghostel-emacsclient-port 63129
  "Loopback TCP port carrying remote `emacsclient' back to this Emacs.
Used as `server-port' here and the `-R' port in `me/ghostel-ensure-tunnel'
— keeping them equal makes the pushed server file valid verbatim on the
remote end; the remote `e' just reads whatever port that file names.
63129, not 63128: a wedged etserver leaked a zombie listener on 63128
(no accept polling; `e' black-holes) that only an etserver restart
clears — the new port sidesteps it."
  :type 'natnum
  :group 'me/terminal)

;; Gated to macOS (the traveller) — the machine that dials `SPC d m'.
;; Mainframe's own emacs loads this config too (devsessions); letting it
;; bind the port there would collide with the remote tunnel listener.
;; etterminal needs on mainframe's loopback, and nothing on mainframe
;; should serve remote `e' anyway.  Mirrors the `system-type' gate in
;; eshell-conf.el.
(when (eq system-type 'darwin)
  (setq server-use-tcp t
        server-host "127.0.0.1"
        server-port me/ghostel-emacsclient-port)
  ;; Swallow the error a second Emacs instance on this machine would raise
  ;; (port already bound): that instance serves `e' just as well.  A daemon
  ;; restarts the server with these settings after init — same values, no-op.
  (ignore-errors (server-start)))

(defun me/ghostel-push-server-file (host)
  "Copy this Emacs's TCP server file to HOST for remote `e'/emacsclient.
Done verbatim — `server-host'/`server-port' above are chosen so the
`127.0.0.1:PORT' inside is exactly what emacsclient needs through the
`-r' reverse tunnel.  Silently skipped when the server isn't up or scp
fails; `e' on the remote then just can't connect until the next session."
  (let ((f (expand-file-name server-name server-auth-dir)))
    (when (file-exists-p f)
      (ignore-errors
        (call-process "scp" nil nil nil "-q" f
                      (format "%s:.emacs-server-remote" host))))))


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
Runs Eternal Terminal (`et -p 00000 m`) and lands in `~/code/example`."
  (interactive)
  (me/ghostel-et "m" "~/code/example" "*mainframe*"))

(defun me/ghostel--et-cd-arg (dir)
  "Return a shell-safe `cd DIR' argument for `et -c'.
DIR is a path on the remote host (a TRAMP localname, or '~').  A
leading `~' is rewritten to `$HOME' so quoting the rest of the path
(when it contains spaces, say) doesn't suppress expansion — a `~'
inside quotes stays literal, `$HOME' still expands."
  (if (string-prefix-p "~" dir)
      (concat "$HOME" (shell-quote-argument (substring dir 1)))
    (shell-quote-argument dir)))

(defvar me/ghostel--tunnel-proc nil
  "Process object of the dedicated `et -N -r' emacsclient tunnel, or nil.
See `me/ghostel-ensure-tunnel'.")

(defvar me/ghostel--health-timer nil
  "Idle timer backing the deferred tunnel health check.
See `me/ghostel-ensure-tunnel'.")

(defun me/ghostel--port-bound-p (host)
  "Return non-nil when HOST binds `me/ghostel-emacsclient-port'.
Bind check only (no emacsclient round-trip) — cheap enough for `SPC
d m' and for polling during a restart.  ssh failure reports nil (not
bound): the spawn attempt that may follow is harmless (et just fails
to connect when the network is down)."
  (let ((script (format "ss -H -tln 'sport = :%d' | grep -q ."
                        me/ghostel-emacsclient-port)))
    (zerop (call-process "ssh" nil nil nil host
                         ;; One shell-quoted argument — ssh joins its
                         ;; args with spaces and the remote login shell
                         ;; re-parses them (the original false-positive
                         ;; probe bug).
                         (concat "sh -c " (shell-quote-argument script))))))

(defun me/ghostel--spawn-tunnel (host)
  "Kill any stale tunnel child of ours and spawn a fresh `et -N -r' to HOST.
Only safe when the remote port is actually free
(`me/ghostel--port-bound-p' said nil) — a `-r' onto etserver's own
listener STFATAL-aborts it (the deliberate exception is the zombie
recovery in `me/ghostel--check-tunnel-health')."
  (when (and me/ghostel--tunnel-proc
             (process-live-p me/ghostel--tunnel-proc))
    (delete-process me/ghostel--tunnel-proc))
  (setq me/ghostel--tunnel-proc
        (start-process "emacsclient-tunnel" nil
                       "et" "-p" me/ghostel-et-port "-N"
                       "-r" (format "%d:%d"
                                    me/ghostel-emacsclient-port
                                    me/ghostel-emacsclient-port)
                       host)))

(defun me/ghostel--schedule-tunnel-health (host)
  "(Re)schedule the deferred tunnel health check for HOST."
  (when me/ghostel--health-timer
    (cancel-timer me/ghostel--health-timer))
  (setq me/ghostel--health-timer
        (run-with-idle-timer 5 nil #'me/ghostel--check-tunnel-health host)))

(defun me/ghostel-ensure-tunnel (host)
  "Ensure a usable ET-carried emacsclient tunnel to HOST (probe, then spawn).
The tunnel is a dedicated `et -N -r' child — ET, not ssh, because ET
sessions survive laptop lid closes / network changes (a core
requirement).  Guard rails around ET 6.2.11's fragile `-r': never
spawn onto a held port — double-listen STFATALs
`TcpSocketHandler::listen' and aborts the whole etserver — and orphan
children (which outlive their Emacs and keep serving fine) make a
held port the common case after an Emacs restart.  So: one cheap ssh
`ss' check; spawn only onto a genuinely free port, hands off when
bound.  Verification/repair is deferred to an idle-time ASYNC health
check (`me/ghostel--check-tunnel-health') — never done here, because
this function runs from `SPC d m' inside a `call-process': the probe
round-trip is answered by THIS Emacs and call-process blocks the
event loop that must answer it, so any synchronous round-trip from
here reports a false `dead' on a perfectly healthy tunnel."
  (unless (me/ghostel--port-bound-p host)
    (me/ghostel--spawn-tunnel host))
  (me/ghostel--schedule-tunnel-health host))

(defun me/ghostel--check-tunnel-health (host)
  "Two-stage probe of HOST's tunnel; repair when dead.  Runs async.
The probe round-trip is answered by THIS Emacs, so it only works
while the event loop is free: the ssh runs via `start-process' from
an idle timer and this Emacs sits idle for its duration.  (A
synchronous version — `call-process' ssh — deadlocks against itself
and always reports `dead'; that bug shipped once.)  States: `up' —
tunnel serves (ours or an orphan's), nothing to do; `free' — nothing
bound, spawn; `dead' — bound but silent: one controlled `-r' abort
dial (clears a leaked etserver map entry via its known double-listen
STFATAL + systemd restart; against a foreign holder like a stale
`ssh -R' it is a graceful no-op), then re-spawn when the port freed.
All remote sh (dash): no bashisms."
  (let ((buf (generate-new-buffer " *tunnel-health*"))
        (script
         (format
          "if ss -H -tln 'sport = :%d' | grep -q .; then timeout 4 emacsclient -n -f ~/.emacs-server-remote -e 1 >/dev/null 2>&1 && echo up || echo dead; else echo free; fi"
          me/ghostel-emacsclient-port)))
    (set-process-sentinel
     (start-process "tunnel-health" buf "ssh" host
                    ;; One shell-quoted argument — see
                    ;; `me/ghostel--port-bound-p'.
                    (concat "sh -c " (shell-quote-argument script)))
     (lambda (proc _event)
       (when (memq (process-status proc) '(exit signal))
         (let ((out (with-current-buffer (process-buffer proc)
                      (buffer-string))))
           (kill-buffer (process-buffer proc))
           ;; The state is the LAST token: ssh warnings may precede it
           ;; in the buffer (stderr merges in).
           (pcase (and (string-match "\\(up\\|dead\\|free\\)\\s-*$" out)
                       (match-string 1 out))
             ((or "up" "unknown") nil)
             ("free" (me/ghostel--spawn-tunnel host))
             ("dead"
              (setq me/ghostel--tunnel-proc
                    (start-process "emacsclient-tunnel-abort" nil
                                   "et" "-p" me/ghostel-et-port "-N"
                                   "-r" (format "%d:%d"
                                                me/ghostel-emacsclient-port
                                                me/ghostel-emacsclient-port)
                                   host))
              (let ((deadline (+ (float-time) 8)) freed)
                (while (and (< (float-time) deadline)
                            (progn (sleep-for 0.5)
                                   (setq freed
                                         (not (me/ghostel--port-bound-p
                                               host))))))
                (if (not freed)
                    (message "Tunnel port %d held by a non-ET listener (stale `ssh -R'?). \
On the host: sudo ss -tlnp sport = :%d; kill the client that opened it."
                             me/ghostel-emacsclient-port
                             me/ghostel-emacsclient-port)
                  (sleep-for 1)      ; let the etserver restart finish
                  (me/ghostel--spawn-tunnel host)
                  (message "etserver tunnel port was wedged; aborted and respawned the tunnel to %s" host)))))))))))

(defun me/ghostel-et (host dir &optional buf-name)
  "Open a fresh Ghostel buffer running Eternal Terminal to HOST in DIR.
`me/ghostel-mainframe' with parameters, so `me/ghostel-here' can reach
any host in `me/ghostel-et-hosts'.  `et -c' types the cd command into
the remote shell as if entered at the prompt; `-e' (`--noexit') keeps
the session open afterwards instead of appending `; exit' (the default
for `-c').  The `et' client itself always runs on this machine —
`me/ghostel-local-exec' pins `default-directory' local.
Also ensures the dedicated `et -N -r' emacsclient tunnel to HOST is up
(`me/ghostel-ensure-tunnel' — never a per-session `-r', that aborts
etserver) and pushes the server file to HOST first."
  (me/ghostel-push-server-file host)
  (me/ghostel-ensure-tunnel host)
  (me/ghostel-local-exec (or buf-name (format "*et %s*" host)) "et"
                         (list "-p" me/ghostel-et-port
                               "-c" (concat "cd "
                                            (me/ghostel--et-cd-arg
                                             (or dir "~")))
                               "-e"
                               host)))

(defun me/eshell-here ()
  "Open a fresh Eshell in this buffer's `default-directory'.
In a Ghostel buffer that's the shell's live directory: OSC 7
working-directory reports keep `default-directory' in sync as the
shell cds around (ghostel injects that integration for local shells;
the mainframe's interactive bash emits it too, so ET sessions report
a TRAMP `/ssh:m:...' name).  A remote directory opens a
TRAMP-connected Eshell on the same host — an ET mainframe session
becomes `m:...' in eshell.  Works from any buffer with a meaningful
`default-directory' (Eshell, Dired, ...)."
  (interactive)
  ;; `eshell' → `generate-new-buffer' inherits the current buffer's
  ;; `default-directory' and `eshell-mode' keeps it, so nothing needs
  ;; rebinding (contrast `me/eshell', which pins it to local `~/').
  (eshell '(4)))

(defun me/ghostel-here ()
  "Open a fresh Ghostel terminal in this buffer's `default-directory'.
In an Eshell buffer that's the prompt's directory (eshell updates
`default-directory' on every cd, incl. `cd m:code').  A local
directory gets a local login shell there — the same spawn as `SPC d
g'.  A remote directory on a host in `me/ghostel-et-hosts' (e.g.
`/ssh:m:~/code/example') gets an Eternal Terminal session to that host
that cds to the same directory (the `SPC d m' transport).  Any other
remote host gets ghostel's own TRAMP spawn — the shell runs on the
remote host through `start-file-process'
(`ghostel--start-process')."
  (interactive)
  (let* ((dir default-directory)
         (host (file-remote-p dir 'host)))
    (if (and host (member host me/ghostel-et-hosts))
        (me/ghostel-et host (or (file-remote-p dir 'localname) "~"))
      ;; Local (or non-ET remote): `ghostel' spawns its shell in
      ;; `default-directory' — locally, or over TRAMP when remote.
      ;; The macOS login-shell skip mirrors `me/terminal' (see
      ;; learnings/ghostel-macos-login-resets-cwd.md); both bindings
      ;; only affect local spawns, so they're harmless for remotes.
      (let* ((default-directory dir)
             (ghostel-macos-login-shell nil)
             (ghostel-shell (list (or (getenv "SHELL") "/bin/bash") "-l")))
        (ghostel '(4))))))

(defun me/shell-swap ()
  "Open the other shell in this buffer's directory (`SPC d s').
In a Ghostel buffer that's a fresh Eshell (`me/eshell-here'); in an
Eshell buffer — or any buffer that isn't a terminal, e.g. Dired — it's
a fresh Ghostel (`me/ghostel-here'), so the key always lands you in
the shell you're not in.  Local dirs stay local; remote dirs follow
the host (TRAMP-connected eshell, ET to mainframe, TRAMP-spawned
ghostel) — see those two functions for the routing."
  (interactive)
  (if (derived-mode-p 'ghostel-mode)
      (me/eshell-here)
    (me/ghostel-here)))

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

;;; --- remember sudo passwords across Emacs restarts -----------------------
;; Ghostel detects sudo/ssh/gpg password prompts (PTY echo-off + a regex)
;; and runs `ghostel-password-prompt-functions' instead of letting you type
;; into the PTY.  The default source is `read-passwd' every time.  Prepend a
;; source that looks up a previously-saved sudo password in `~/.authinfo'
;; (mode 0600, not in the repo) and, on a miss, prompts once then writes
;; the entry.  Survives reboot because the file is on disk; macOS Keychain
;; create is a stub in Emacs so authinfo is the persistent store that
;; Emacs can both read and write.  See
;; `learnings/ghostel-sudo-password-auth-source.md'.
(require 'auth-source)

(defcustom me/ghostel-sudo-authinfo-file
  (expand-file-name "~/.authinfo")
  "Netrc file that stores the remembered sudo password.
Looked up and written by `me/ghostel-sudo-password-source'.  Kept out of
version control; created with mode 0600 on first save."
  :type 'file
  :group 'me/terminal)

(defcustom me/ghostel-sudo-retry-seconds 8.0
  "Window during which a just-submitted sudo password is not retried.
A wrong cached password makes sudo reprint the prompt; without this
guard the hook would keep sending the same secret.  A later, unrelated
sudo (minutes later) looks the password up again."
  :type 'number
  :group 'me/terminal)

(defvar-local me/ghostel--sudo-cache-tried-at nil
  "`float-time' of the last sudo-password cache attempt in this buffer.")

(defun me/ghostel--sudo-auth-host ()
  "Return the auth-source :host for a sudo password in this buffer.
Local shells use the stable token `localhost' (macOS `system-name' can
gain/lose `.local').  A TRAMP-spawned ghostel uses the remote host."
  (or (file-remote-p default-directory 'host) "localhost"))

(defun me/ghostel--sudo-auth-user (row)
  "Return the sudo username implied by ROW, or the current login name.
Linux sudo prints `[sudo] password for USER:'; macOS prints `Password:'
and the user has to come from the login name / TRAMP user."
  (or (and row
           (string-match "\\[sudo\\] .+ for \\([^:]+\\):" row)
           (match-string 1 row))
      (file-remote-p default-directory 'user)
      (user-login-name)))

(defun me/ghostel--recent-output-has-sudo-p ()
  "Return non-nil if the last ~40 lines of this buffer mention sudo.
macOS sudo's prompt is just `Password:', so the command line above
(`sudo brew ...') is what identifies the prompt as sudo rather than
ssh/gpg."
  (save-excursion
    (let* ((end (point-max))
           (start (progn (goto-char end)
                         (forward-line -40)
                         (point))))
      (string-match-p "\\bsudo\\b"
                      (buffer-substring-no-properties start end)))))

(defun me/ghostel--sudo-prompt-p (row)
  "Return non-nil if ROW (and nearby buffer text) looks like a sudo prompt.
Does not treat generic ssh/gpg password prompts as sudo, so we never
auto-submit the login password to some other program."
  (or (and row (string-match-p "\\[sudo\\]\\|sudo:.*password" row))
      (me/ghostel--recent-output-has-sudo-p)))

(defun me/ghostel--netrc-quote (s)
  "Quote S for a netrc password field when it contains spaces or `#\"'."
  (if (string-match-p "[ \t\"#]" s)
      (concat "\"" (replace-regexp-in-string "[\"\\]" "\\\\\\&" s) "\"")
    s))

(defun me/ghostel--sudo-password-lookup (row)
  "Return the saved sudo password for this buffer, or nil."
  (let ((auth-sources (cons me/ghostel-sudo-authinfo-file auth-sources)))
    (auth-source-pick-first-password
     :host (me/ghostel--sudo-auth-host)
     :user (me/ghostel--sudo-auth-user row)
     :port "sudo")))

(defun me/ghostel--sudo-password-save (row password)
  "Write PASSWORD as the sudo secret for this buffer's host/user.
Replaces any existing `port sudo' line for that host/user so a typed
correction overwrites a stale cache.  `auth-source-search :delete' does
not persist on the netrc backend, so this rewrites the file."
  (let* ((host (me/ghostel--sudo-auth-host))
         (user (me/ghostel--sudo-auth-user row))
         (file me/ghostel-sudo-authinfo-file)
         (pat (format "^machine %s login %s port sudo .*\n?"
                      (regexp-quote host) (regexp-quote user)))
         (line (format "machine %s login %s port sudo password %s\n"
                       host user (me/ghostel--netrc-quote password))))
    (with-temp-buffer
      (when (file-exists-p file)
        (insert-file-contents file))
      (goto-char (point-min))
      (while (re-search-forward pat nil t)
        (replace-match ""))
      (goto-char (point-max))
      (unless (or (bobp) (eq (char-before) ?\n))
        (insert "\n"))
      (insert line)
      (let ((make-backup-files nil))
        (write-region (point-min) (point-max) file nil 'silent))
      (set-file-modes file #o600))
    (auth-source-forget-all-cached)))

(defun me/ghostel--sudo-password-cached (row)
  "Return a saved sudo password unless one was just tried in this buffer."
  (let ((now (float-time)))
    (unless (and me/ghostel--sudo-cache-tried-at
                 (< (- now me/ghostel--sudo-cache-tried-at)
                    me/ghostel-sudo-retry-seconds))
      (setq me/ghostel--sudo-cache-tried-at now)
      (me/ghostel--sudo-password-lookup row))))

(defun me/ghostel--sudo-password-read-and-store (row)
  "Prompt for a sudo password and remember it for later sessions."
  (let ((pw (read-passwd (concat (or row "Password:") " "))))
    (setq me/ghostel--sudo-cache-tried-at (float-time))
    (when (and pw (not (string-empty-p pw)))
      (me/ghostel--sudo-password-save row pw)
      pw)))

(defun me/ghostel-sudo-password-source (row)
  "Ghostel password source that remembers the local sudo password.
ROW is the cursor-row text (may be nil).  Returns the password or nil
so other sources (ssh, gpg, the default `read-passwd') still run."
  (when (me/ghostel--sudo-prompt-p row)
    (or (me/ghostel--sudo-password-cached row)
        (me/ghostel--sudo-password-read-and-store row))))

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
  (define-key ghostel-mode-map (kbd "S-<escape>") #'me/ghostel-send-escape)
  ;; Prepend so a cached sudo password wins; nil falls through to
  ;; `ghostel--default-password-source' for ssh/gpg/etc.
  (add-hook 'ghostel-password-prompt-functions
            #'me/ghostel-sudo-password-source))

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
;;             (ensures the `et -N -r' emacsclient tunnel + server file
;;             so `e FILE' there opens the file in this Emacs over
;;             TRAMP — see `me/ghostel-emacsclient-port')
;;   SPC d s — this buffer's dir in the *other* shell: Ghostel buffer →
;;             fresh Eshell (TRAMP when remote); anything else → fresh
;;             Ghostel (ET to mainframe, local login shell locally,
;;             TRAMP spawn for other remotes)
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
   '("ds" . me/shell-swap)
   ;; SPC i m — Claude Code in a Ghostel buffer, working dir $NOTES_DIR.
   ;; `i h' (browsel-gemini-send) is the other AI-dispatch key under this
   ;; prefix, so the LLM tools are grouped under SPC i.
   '("i m" . me/ghostel-claude-notes)))

(provide 'terminal)
