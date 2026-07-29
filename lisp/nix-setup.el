;;; nix-setup.el --- Nix language editing -*- lexical-binding: t; -*-
;;;
;;; `nix-mode' is the major mode for the Nix expression language:
;;; font-lock (syntax highlighting) + indentation for `.nix' files.
;;; Mirrors `markdown-setup.el' — no LSP, tree-sitter, formatter, NixOS
;;; option lookup, or completion is wired up here (see Doom's :lang nix
;;; module for that menu).  The bundled `nix-build'/`nix-shell'/`nix-repl'
;;; commands are available via `M-x' once the mode loads.
;;;
;;; `flake.lock' (Nix flake lockfiles) is JSON, so route it to
;;; `json-mode' instead of `fundamental-mode'.  `json-mode' is a small
;;; external package whose autoloads already claim `*.json'; only the
;;; flake.lock alias is added below.

(use-package json-mode
  :mode "\\.json\\'")

(use-package nix-mode
  :mode "\\.nix\\'")

;; flake.lock is JSON.  `json-mode' owns `*.json' via its autoloads; add
;; the flake.lock alias by hand.  A leading slash anchors it to the
;; basename, so `foo/flake.lock' matches but `notflake.lock' does not.
(add-to-list 'auto-mode-alist '("/flake\\.lock\\'" . json-mode))

(provide 'nix-setup)
;;; nix-setup.el ends here
