;;; my-themes-common.el --- shared helpers for personal theme overrides -*- lexical-binding: t; -*-
;;;
;;; Code shared across every per-theme override file in this directory.
;;; Each per-theme file (e.g. `my-tokyonight-moon-overrides-theme.el')
;;; requires this module and uses its helpers to build its face specs,
;;; so adding a new override theme is a matter of picking colors — not
;;; copy-pasting boilerplate.

;;; Code:

(require 'cl-lib)

(defun my/themes-hex-to-rgb (hex)
  "Return (R G B) list of 0-255 integers from #RRGGBB HEX."
  (list (string-to-number (substring hex 1 3) 16)
        (string-to-number (substring hex 3 5) 16)
        (string-to-number (substring hex 5 7) 16)))

(defun my/themes-blend (fg bg ratio)
  "Blend FG over BG by RATIO (0=BG, 1=FG). Both are #RRGGBB hex strings."
  (cl-destructuring-bind (fr fgg fb) (my/themes-hex-to-rgb fg)
    (cl-destructuring-bind (br bgg bb) (my/themes-hex-to-rgb bg)
      (format "#%02x%02x%02x"
              (round (+ (* ratio fr) (* (- 1 ratio) br)))
              (round (+ (* ratio fgg) (* (- 1 ratio) bgg)))
              (round (+ (* ratio fb) (* (- 1 ratio) bb)))))))

(defun my/themes-rainbow-heading-specs (bg colors)
  "Return (FACE SPEC) pairs for outline, org-level, markdown-header faces.
BG is the base background hex (used for blending).  COLORS is a list
of hex strings, one per heading level (8 is conventional).

Each level gets:
  - a bold foreground from COLORS
  - a 10%-blended background (matching folke's
    `@markup.heading.N.markdown' spec in tokyonight.nvim's
    treesitter.lua)

`org-level-N' inherits from `outline-N' so both stay in sync; markdown
gets its own copy since `markdown-header-face-N' does not inherit
outline by default.

The return value is suitable for splicing into `custom-theme-set-faces'
via `apply'."
  (cl-loop
   for color in colors
   for i from 1
   for blended = (my/themes-blend color bg 0.1)
   for outline-sym = (intern (format "outline-%d" i))
   for org-sym     = (intern (format "org-level-%d" i))
   for md-sym      = (intern (format "markdown-header-face-%d" i))
   append (list
           `(,outline-sym ((t (:foreground ,color :background ,blended :weight bold))))
           `(,org-sym     ((t (:inherit ,outline-sym))))
           `(,md-sym      ((t (:foreground ,color :background ,blended :weight bold)))))))

(provide 'my-themes-common)
;;; my-themes-common.el ends here
