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

;; The cached index goes stale: MELPA deletes old tarballs, so installing
;; a package new to this config 404s ("vertico-<old-version>.tar: Not
;; found") and, with `use-package-expand-minimally', aborts init.
;; Refresh the index once and retry with the package *name* (a stale
;; `package-desc' would just 404 again).
(define-advice package-install (:around (orig pkg &rest args) refresh-stale-index)
  (condition-case nil
      (apply orig pkg args)
    (error
     (package-refresh-contents)
     (apply orig (if (package-desc-p pkg) (package-desc-name pkg) pkg) args))))

(require 'use-package)

(setq use-package-always-defer t
      use-package-always-ensure t
      use-package-expand-minimally t)

(provide 'package-setup)
