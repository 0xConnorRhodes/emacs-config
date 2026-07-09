;;; my-tokyonight-moon-overrides-theme.el --- rainbow headings for tokyonight-moon -*- lexical-binding: t; -*-
;;;
;;; Auto-loaded by `theme-setup.el' when `tokyonight-moon' is the active
;;; theme; auto-disabled when switching to a theme that has no matching
;;; override (modus-vivendi, doom-one, etc.).
;;;
;;; Applies folke's `rainbow' array from tokyonight.nvim's
;;; lua/tokyonight/colors/init.lua — { blue yellow green teal magenta
;;; purple orange red } — with the 10%-blended backgrounds that
;;; `@markup.heading.N.markdown' gets in treesitter.lua (line 103-105).
;;; Source of truth is `outline-N'; `org-level-N' inherits from it.

;;; Code:

(deftheme my-tokyonight-moon-overrides
  "Rainbow heading overrides for `tokyonight-moon'.
Intended to be loaded on top of xuchengpeng/tokyonight-themes moon
variant, not standalone.")

(let* (;; moon palette (must match tokyonight-themes moon variant)
       (bg "#222436")
       (blue    "#82aaff")
       (yellow  "#ffc777")
       (green   "#c3e88d")
       (teal    "#4fd6be")
       (magenta "#c099ff")
       (purple  "#fca7ea")
       (orange  "#ff966c")
       (red     "#ff757f")
       ;; Pre-computed blend_bg(color, 0.1) = 0.1*color + 0.9*bg against bg=#222436.
       ;; Recompute if you ever change the base bg.
       (blue-bg    "#2c314a")
       (yellow-bg  "#38343c")
       (green-bg   "#32383f")
       (teal-bg    "#263644")
       (magenta-bg "#32304a")
       (purple-bg  "#383148")
       (orange-bg  "#382f3b")
       (red-bg     "#382c3d"))
  (ignore bg)  ; documented for reference; blends above bake it in

  (custom-theme-set-faces
   'my-tokyonight-moon-overrides

   ;; outline-N — source of truth. Many modes (info, help, occur,
   ;; outline-minor-mode, etc.) inherit from these.
   `(outline-1 ((t (:foreground ,blue    :background ,blue-bg    :weight bold))))
   `(outline-2 ((t (:foreground ,yellow  :background ,yellow-bg  :weight bold))))
   `(outline-3 ((t (:foreground ,green   :background ,green-bg   :weight bold))))
   `(outline-4 ((t (:foreground ,teal    :background ,teal-bg    :weight bold))))
   `(outline-5 ((t (:foreground ,magenta :background ,magenta-bg :weight bold))))
   `(outline-6 ((t (:foreground ,purple  :background ,purple-bg  :weight bold))))
   `(outline-7 ((t (:foreground ,orange  :background ,orange-bg  :weight bold))))
   `(outline-8 ((t (:foreground ,red     :background ,red-bg     :weight bold))))

   ;; org-level-N does NOT auto-inherit outline-N — explicit inherit
   ;; keeps the rainbow in sync if outline-N is ever restyled.
   `(org-level-1 ((t (:inherit outline-1))))
   `(org-level-2 ((t (:inherit outline-2))))
   `(org-level-3 ((t (:inherit outline-3))))
   `(org-level-4 ((t (:inherit outline-4))))
   `(org-level-5 ((t (:inherit outline-5))))
   `(org-level-6 ((t (:inherit outline-6))))
   `(org-level-7 ((t (:inherit outline-7))))
   `(org-level-8 ((t (:inherit outline-8))))

   ;; markdown-header-face-N — does not inherit outline-N either.
   `(markdown-header-face-1 ((t (:foreground ,blue    :background ,blue-bg    :weight bold))))
   `(markdown-header-face-2 ((t (:foreground ,yellow  :background ,yellow-bg  :weight bold))))
   `(markdown-header-face-3 ((t (:foreground ,green   :background ,green-bg   :weight bold))))
   `(markdown-header-face-4 ((t (:foreground ,teal    :background ,teal-bg    :weight bold))))
   `(markdown-header-face-5 ((t (:foreground ,magenta :background ,magenta-bg :weight bold))))
   `(markdown-header-face-6 ((t (:foreground ,purple  :background ,purple-bg  :weight bold))))
   `(markdown-header-face-7 ((t (:foreground ,orange  :background ,orange-bg  :weight bold))))
   `(markdown-header-face-8 ((t (:foreground ,red     :background ,red-bg     :weight bold))))))

(provide-theme 'my-tokyonight-moon-overrides)
;;; my-tokyonight-moon-overrides-theme.el ends here
