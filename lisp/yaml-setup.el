;;; yaml-setup.el --- YAML editing -*- lexical-binding: t; -*-
;;;
;;; `yaml-mode' is the major mode for the YAML file format: font-lock
;;; (syntax highlighting), indentation, and imenu.  Mirrors
;;; `markdown-setup.el' / `nix-setup.el' — no LSP, tree-sitter, schema
;;; validation, formatter, or completion is wired up here (see Doom's
;;; :lang yaml module for that menu, of which only the baseline
;;; `yaml-mode' package is included).

(use-package yaml-mode
  :mode "\\.ya?ml\\'")

(provide 'yaml-setup)
;;; yaml-setup.el ends here
