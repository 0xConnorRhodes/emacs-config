;;; tramp-setup.el --- remote file editing config -*- lexical-binding: t; -*-
;;;
;;; TRAMP (Transparent Remote Access, Multiple Protocols) is Emacs's built-in
;;; way to edit files on remote hosts as if they were local. This module
;;; holds settings that only make sense for remote editing.

;;; Code:
(require 'tramp)
(require 'tramp-sh) ; defines `tramp-use-scp-direct-remote-copying'

;;; --- run mainframe connections through dash ------------------------------
;; By default TRAMP spawns the remote login shell for its inline connection.
;; Pin mainframe (`/ssh:m:') to dash instead: faster, strict-POSIX, and —
;; being non-login/non-interactive — it sources none of ~/.bash_profile or
;; ~/.bashrc, so the login bash is free to be customised for interactive SSH
;; without affecting TRAMP.  On NixOS dash lives at
;; /run/current-system/sw/bin/dash once added to environment.systemPackages
;; (see hosts/mainframe/packages.nix).  Scoped to host "m" only; other ssh
;; targets keep the default (/bin/sh).
(add-to-list 'tramp-connection-properties
             (list (regexp-quote "/ssh:m:")
                   "remote-shell"
                   "/run/current-system/sw/bin/dash"))

;; Use scp directly for remote-to-remote copies; skip remote lock files and
;; visited-file auto-saves (sole editor on these hosts → fewer round-trips).
(setq tramp-use-scp-direct-remote-copying t)
(setq remote-file-name-inhibit-locks t)
(setq remote-file-name-inhibit-auto-save-visited t)

;;; --- keep VC off remote files --------------------------------------------
;; When a file is opened, Emacs's Version Control backend (vc) walks up the
;; directory tree running `git' (or the VCS du jour) to surface branch info
;; and per-file status.  Over TRAMP every directory walk is a round-trip
;; shell invocation on the remote host, so opening a single remote file can
;; stall Emacs for seconds while several remote `git' commands fire.
;;
;; `vc-ignore-dir-regexp' tells vc to stop its upward search at any directory
;; whose name matches it.  Appending `tramp-file-name-regexp' extends that so
;; any TRAMP path (e.g. `/ssh:host:/...') is treated as a wall: vc won't
;; probe the remote filesystem at all.  Local repos are unaffected.
(setq vc-ignore-dir-regexp
      (format "%s\\|%s"
              vc-ignore-dir-regexp
              tramp-file-name-regexp))

(provide 'tramp-setup)
;;; tramp-setup.el ends here
