;;; my-tokyonight-moon-overrides-theme.el --- rainbow headings for tokyonight-moon -*- lexical-binding: t; -*-
;;;
;;; Auto-loaded by `theme-setup.el' when `tokyonight-moon' is the active
;;; base theme; auto-disabled when switching to a theme with no matching
;;; override.
;;;
;;; Colors are folke's `rainbow' array from tokyonight.nvim's
;;; lua/tokyonight/colors/init.lua (line 68-77):
;;;   { blue yellow green teal magenta purple orange red }
;;; Backgrounds come from the 10%-blend formula in `my-themes-common'.

;;; Code:

(require 'my-themes-common)

(deftheme my-tokyonight-moon-overrides
  "Rainbow heading overrides for `tokyonight-moon'.")

(let ((bg "#222436")
      ;; moon palette — keep in sync with lua/tokyonight/colors/moon.lua
      (rainbow (list
                     "#ffc777"   ; yellow
                     "#c3e88d"   ; green
                     "#4fd6be"   ; teal
                     "#c099ff"   ; magenta
                     "#fca7ea"   ; purple
                     "#ff966c"   ; orange
                     "#ff757f"   ; red
                     "#82aaff"   ; blue
                     ))) ; red
  (apply #'custom-theme-set-faces
         'my-tokyonight-moon-overrides
         (my/themes-rainbow-heading-specs bg rainbow)))

(provide-theme 'my-tokyonight-moon-overrides)
;;; my-tokyonight-moon-overrides-theme.el ends here
