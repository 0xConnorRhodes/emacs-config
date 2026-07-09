;;; package-setup.el --- package.el + use-package bootstrap -*- lexical-binding: t; -*-
;;;
;;; Replaces the previous elpaca bootstrap. package.el is built into Emacs;
;;; use-package (bundled since Emacs 29) provides the `:ensure' and `:vc'
;;; keywords. Archives: GNU + Nongnu ELPA (built-in packages) and MELPA
;;; (community packages: meow, ghostel, etc.).
;;;
;;; Git-only packages (e.g. tokyonight-themes) use the `:vc' keyword in
;;; their `use-package' form, which drives `package-vc-install' and bypasses
;;; the archive entirely.

(require 'package)

(setq package-archives
      '(("gnu"    . "https://elpa.gnu.org/packages/")
        ("nongnu" . "https://elpa.nongnu.org/nongnu/")
        ("melpa"  . "https://melpa.org/packages/")))

(package-initialize)

;; On first run, fetch the archive index so `:ensure' can install missing
;; packages. Subsequent starts reuse the cached index from `elpa/' and skip
;; the network round-trip. `:vc' installs clone directly from git and don't
;; depend on this.
(unless package-archive-contents
  (package-refresh-contents))

(require 'use-package)

(setq use-package-always-defer t
      use-package-always-ensure t
      use-package-expand-minimally t)

(provide 'package-setup)
