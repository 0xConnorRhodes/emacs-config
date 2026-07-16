;;; tramp-setup.el --- remote file editing config -*- lexical-binding: t; -*-
;;;
;;; TRAMP (Transparent Remote Access, Multiple Protocols) is Emacs's built-in
;;; way to edit files on remote hosts as if they were local. This module
;;; holds settings that only make sense for remote editing.

;;; --- keep VC off remote files --------------------------------------------
;; When a file is opened, Emacs's Version Control backend (vc) walks up the
;; directory tree running `git` (or the VCS du jour) to surface branch info
;; and per-file status.  Over TRAMP every directory walk is a round-trip
;; shell invocation on the remote host, so opening a single remote file can
;; stall Emacs for seconds while several remote `git` commands fire.
;;
;; `vc-ignore-dir-regexp' tells vc to stop its upward search at any directory
;; whose name matches it.  Appending `tramp-file-name-regexp' extends that so
;; any TRAMP path (e.g. `/ssh:host:/...') is treated as a wall: vc won't
;; probe the remote filesystem at all.  Local repos are unaffected.
;;
;; Both variables must already be defined before we splice them, so defer the
;; `setq' until `tramp' has loaded (vc-hooks is loaded by default at startup,
;; so `vc-ignore-dir-regexp' is already bound by then).
(use-package tramp
  :ensure nil
  :config
  (setq vc-ignore-dir-regexp
        (format "%s\\|%s"
                vc-ignore-dir-regexp
                tramp-file-name-regexp)))

(provide 'tramp-setup)
