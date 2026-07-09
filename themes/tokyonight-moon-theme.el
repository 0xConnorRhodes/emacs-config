;;; tokyonight-moon-theme.el --- TokyoNight "moon" (LazyVim default) for Emacs -*- lexical-binding: t; -*-

;; Author: Connor Rhodes
;; Version: 1.0
;; Keywords: faces, theme
;; URL: https://github.com/folke/tokyonight.nvim
;; Package-Requires: ((emacs "24.1"))

;; This file is not part of GNU Emacs.

;;; Commentary:

;; A port of folke/tokyonight.nvim's "moon" style to Emacs.  LazyVim
;; (https://github.com/LazyVim/LazyVim) ships `tokyonight.nvim' with
;; `opts = { style = "moon" }', so the "moon" palette — NOT the more
;; widely-known "night" / "storm" palettes — is what LazyVim users
;; actually see by default.
;;
;; Colors are lifted verbatim from `lua/tokyonight/colors/moon.lua' and
;; the highlight groups mirror `lua/tokyonight/groups/{base,treesitter}
;; .lua'.  In particular, the markdown headline rainbow (one color per
;; level, with a 10%-blended background — matching
;; `@markup.heading.N.markdown' in treesitter.lua) is applied to BOTH
;; `markdown-header-face-N' and `org-level-N' so heading text shows up
;; in the same variable per-level colors in either buffer type.

;;; Code:

(deftheme tokyonight-moon
  "TokyoNight 'moon' style — the LazyVim default colorscheme.
Port of folke/tokyonight.nvim (moon palette).")

(let*
    (;; --- raw palette (lua/tokyonight/colors/moon.lua) --------------------
     (bg             "#222436")
     (bg-dark        "#1e2030")
     (bg-dark1       "#191b29")
     (bg-highlight   "#2f334d")
     (terminal-black "#444a73")

     (blue           "#82aaff")
     (blue0          "#3e68d7")
     (blue1          "#65bcff")
     (blue2          "#0db9d7")
     (blue5          "#89ddff")
     (blue6          "#b4f9f8")
     (blue7          "#394b70")

     (comment        "#636da6")
     (cyan           "#86e1fc")
     (dark3          "#545c7e")
     (dark5          "#737aa2")

     (fg             "#c8d3f5")
     (fg-dark        "#828bb8")
     (fg-gutter      "#3b4261")

     (green          "#c3e88d")
     (green1         "#4fd6be")
     (green2         "#41a6b5")

     (magenta        "#c099ff")
     (magenta2       "#ff007c")
     (orange         "#ff966c")
     (purple         "#fca7ea")

     (red            "#ff757f")
     (red1           "#c53b53")
     (teal           "#4fd6be")
     (yellow         "#ffc777")

     ;; --- derived colors (lua/tokyonight/colors/init.lua) -----------------
     ;; blend_bg(color, amount)  =>  color*amount + bg*(1-amount)
     (black          "#1b1d2b")
     (border         "#1b1d2b")
     (border-hl      "#589ed7")
     (bg-popup       "#1e2030")        ; = bg_dark
     (bg-statusline  "#1e2030")        ; = bg_dark
     (bg-sidebar     "#222436")        ; = bg
     (bg-float       "#222436")        ; = bg
     (bg-visual      "#2d3f76")        ; blend_bg(blue0, 0.4)
     (bg-search      "#3e68d7")        ; = blue0
     (fg-sidebar     "#828bb8")        ; = fg_dark
     (fg-float       "#c8d3f5")        ; = fg

     (error          "#c53b53")        ; = red1
     (todo           "#82aaff")        ; = blue
     (warning        "#ffc777")        ; = yellow
     (info           "#0db9d7")        ; = blue2
     (hint           "#4fd6be")        ; = teal

     (diff-add       "#2a4456")        ; blend_bg(green2, 0.25)
     (diff-del       "#4b2a3d")        ; blend_bg(red1,   0.25)
     (diff-chg       "#252a3f")        ; blend_bg(blue7,  0.15)

     ;; rainbow palette (lua/tokyonight/colors/init.lua)
      ;; order = { yellow, green, teal, magenta, purple, orange, red, blue }
      (rb1-fg yellow) (rb1-bg "#38343c")    ; blend_bg(yellow,  0.1)
      (rb2-fg green)  (rb2-bg "#32383f")    ; blend_bg(green,   0.1)
      (rb3-fg teal)   (rb3-bg "#263644")    ; blend_bg(teal,    0.1)
      (rb4-fg magenta)(rb4-bg "#32304a")    ; blend_bg(magenta, 0.1)
      (rb5-fg purple) (rb5-bg "#383148")    ; blend_bg(purple,  0.1)
      (rb6-fg orange) (rb6-bg "#382f3b")    ; blend_bg(orange,  0.1)
      (rb7-fg red)    (rb7-bg "#382c3d")    ; blend_bg(red,     0.1)
      (rb8-fg blue)   (rb8-bg "#2c314a"))   ; blend_bg(blue,    0.1)

  ;; Raw palette entries that are referenced only inside the derived-color
  ;; comments above (their blended results are what actually get used).
  (ignore bg-dark1 blue0 blue2 blue7 dark3 green2 magenta2
          bg-sidebar bg-float fg-float todo)

  (custom-theme-set-faces
   'tokyonight-moon

   ;; ---------------- basic editor ----------------
   `(default                          ((t (:foreground ,fg :background ,bg))))
   `(cursor                           ((t (:background ,fg :foreground ,bg))))
   `(fringe                           ((t (:foreground ,dark5 :background ,bg))))
   `(vertical-border                  ((t (:foreground ,border))))
   `(internal-border                  ((t (:background ,bg))))
   `(minibuffer-prompt                ((t (:foreground ,blue))))
   `(region                           ((t (:background ,bg-visual))))
   `(secondary-selection              ((t (:background ,bg-highlight))))
   `(highlight                        ((t (:background ,bg-highlight))))
   `(hl-line                          ((t (:background ,bg-highlight))))
   `(shadow                           ((t (:foreground ,comment))))
   `(match                            ((t (:background ,bg-search :foreground ,fg))))
   `(lazy-highlight                   ((t (:background ,bg-search :foreground ,fg))))
   `(isearch                          ((t (:background ,orange :foreground ,black))))
   `(isearch-fail                     ((t (:background ,red1 :foreground ,fg))))
   `(query-replace                    ((t (:background ,bg-search))))
   `(show-paren-match                 ((t (:foreground ,orange :weight bold))))
   `(show-paren-mismatch              ((t (:foreground ,red :weight bold))))
   `(trailing-whitespace              ((t (:background ,red1))))
   `(whitespace-trailing              ((t (:background ,red1))))
   `(whitespace-tab                   ((t (:foreground ,fg-gutter))))
   `(whitespace-space                 ((t (:foreground ,fg-gutter))))

   `(link                             ((t (:underline t :foreground ,teal))))
   `(link-visited                     ((t (:underline t :foreground ,magenta))))

   `(success                          ((t (:foreground ,green1))))
   `(warning                          ((t (:foreground ,warning))))
   `(error                            ((t (:foreground ,error))))

   `(font-lock-builtin-face           ((t (:foreground ,blue1))))
   `(font-lock-comment-face           ((t (:foreground ,comment :italic t))))
   `(font-lock-comment-delimiter-face ((t (:foreground ,comment))))
   `(font-lock-constant-face          ((t (:foreground ,orange))))
   `(font-lock-doc-face               ((t (:foreground ,yellow))))
   `(font-lock-doc-markup-face        ((t (:foreground ,yellow))))
   `(font-lock-function-name-face     ((t (:foreground ,blue))))
   `(font-lock-keyword-face           ((t (:foreground ,purple))))
   `(font-lock-negation-char-face     ((t (:foreground ,blue5))))
   `(font-lock-preprocessor-face      ((t (:foreground ,cyan))))
   `(font-lock-reference-face         ((t (:foreground ,green1))))
   `(font-lock-string-face            ((t (:foreground ,green))))
   `(font-lock-type-face              ((t (:foreground ,blue1))))
   `(font-lock-variable-name-face     ((t (:foreground ,fg))))
   `(font-lock-warning-face           ((t (:foreground ,warning))))
   `(font-lock-regexp-grouping-backslash ((t (:foreground ,magenta))))
   `(font-lock-regexp-grouping-construct ((t (:foreground ,blue6))))
   `(font-lock-escape-face            ((t (:foreground ,magenta))))
   `(font-lock-operator-face          ((t (:foreground ,blue5))))
   `(font-lock-property-name-face     ((t (:foreground ,green1))))
   `(font-lock-punctuation-face       ((t (:foreground ,fg-dark))))
   `(font-lock-bracket-face           ((t (:foreground ,fg-dark))))
   `(font-lock-delimiter-face         ((t (:foreground ,blue5))))

   `(line-number                      ((t (:foreground ,fg-gutter :background ,bg))))
   `(line-number-current-line         ((t (:foreground ,orange :background ,bg-highlight :weight bold))))
   `(line-number-major-tick           ((t (:foreground ,orange :weight bold))))
   `(line-number-minor-tick           ((t (:foreground ,fg-gutter))))
   `(line-number-width                ((t (:background ,bg))))

   `(header-line                      ((t (:foreground ,fg-dark :background ,bg-dark :box nil))))
   `(tab-bar                          ((t (:foreground ,fg-gutter :background ,bg-statusline))))
   `(tab-bar-tab                      ((t (:foreground ,black :background ,blue))))
   `(tab-bar-tab-inactive             ((t (:foreground ,fg-gutter :background ,bg-statusline))))
   `(tab-line                         ((t (:background ,bg-statusline))))

   ;; mode-line mirrors tokyonight's lualine (dark status bar)
   `(mode-line                        ((t (:foreground ,fg-sidebar :background ,bg-statusline :box nil))))
   `(mode-line-inactive               ((t (:foreground ,fg-gutter :background ,bg-statusline :box nil))))
   `(mode-line-emphasis               ((t (:foreground ,blue :weight bold))))
   `(mode-line-highlight              ((t (:foreground ,orange :box nil))))
   `(mode-line-buffer-id              ((t (:foreground ,blue :weight bold))))

   `(tooltip                          ((t (:foreground ,fg :background ,bg-popup))))

   ;; ---------------- company / corfu / completions ----------------
   `(completions-common-part          ((t (:foreground ,blue1 :background ,bg-popup))))
   `(completions-first-difference     ((t (:foreground ,orange :weight bold))))
   `(corfu-default                    ((t (:foreground ,fg :background ,bg-popup))))
   `(corfu-current                    ((t (:background ,fg-gutter))))
   `(corfu-barbar                     ((t (:foreground ,fg-gutter :background ,bg-popup))))
   `(corfu-border                     ((t (:background ,border-hl))))
   `(company-tooltip                  ((t (:foreground ,fg :background ,bg-popup))))
   `(company-tooltip-selection        ((t (:background ,fg-gutter))))
   `(company-tooltip-common           ((t (:foreground ,blue1))))
   `(company-tooltip-annotation       ((t (:foreground ,comment))))
   `(company-scrollbar-bg             ((t (:background ,fg-gutter))))
   `(company-preview-common           ((t (:foreground ,blue1))))

   ;; ---------------- flymake / flycheck ----------------
   `(flymake-error                    ((t (:underline (:style wave :color ,error)))))
   `(flymake-warning                  ((t (:underline (:style wave :color ,warning)))))
   `(flymake-note                     ((t (:underline (:style wave :color ,hint)))))
   `(flycheck-error                   ((t (:underline (:style wave :color ,error)))))
   `(flycheck-warning                 ((t (:underline (:style wave :color ,warning)))))
   `(flycheck-info                    ((t (:underline (:style wave :color ,info)))))
   `(flycheck-fringe-error            ((t (:foreground ,error))))
   `(flycheck-fringe-warning          ((t (:foreground ,warning))))
   `(flycheck-fringe-info             ((t (:foreground ,info))))

   ;; ---------------- diff ----------------
   `(diff-added                       ((t (:background ,diff-add :foreground ,green))))
   `(diff-removed                     ((t (:background ,diff-del :foreground ,red))))
   `(diff-changed                     ((t (:background ,diff-chg :foreground ,blue5))))
   `(diff-refine-added                ((t (:background ,green :foreground ,black))))
   `(diff-refine-removed              ((t (:background ,red :foreground ,black))))
   `(diff-context                     ((t (:foreground ,fg))))
   `(diff-header                      ((t (:foreground ,blue))))
   `(diff-hunk-header                 ((t (:foreground ,magenta :background ,bg-highlight))))
   `(diff-function                    ((t (:foreground ,blue1))))

   ;; ---------------- dired ----------------
   `(dired-directory                  ((t (:foreground ,blue))))
   `(dired-marked                     ((t (:foreground ,orange :weight bold))))
   `(dired-symlink                    ((t (:foreground ,teal))))
   `(dired-mark                       ((t (:foreground ,magenta))))
   `(dired-header                     ((t (:foreground ,blue :weight bold))))
   `(dired-ignored                    ((t (:foreground ,comment))))
   `(dired-flagged                    ((t (:foreground ,red))))
   `(dired-perm-write                 ((t (:foreground ,fg-dark))))

   ;; ---------------- outline ----------------
   ;; Source of truth for the headline rainbow. Many non-org modes (info,
   ;; help, occur, markdown via outline-minor-mode, etc.) inherit from
   ;; outline-N, so defining it here gives them all the rainbow.
   `(outline-1                        ((t (:foreground ,rb1-fg :background ,rb1-bg :weight bold :overline nil))))
   `(outline-2                        ((t (:foreground ,rb2-fg :background ,rb2-bg :weight bold))))
   `(outline-3                        ((t (:foreground ,rb3-fg :background ,rb3-bg :weight bold))))
   `(outline-4                        ((t (:foreground ,rb4-fg :background ,rb4-bg :weight bold))))
   `(outline-5                        ((t (:foreground ,rb5-fg :background ,rb5-bg :weight bold))))
   `(outline-6                        ((t (:foreground ,rb6-fg :background ,rb6-bg :weight bold))))
   `(outline-7                        ((t (:foreground ,rb7-fg :background ,rb7-bg :weight bold))))
   `(outline-8                        ((t (:foreground ,rb8-fg :background ,rb8-bg :weight bold))))

   ;; ---------------- org mode ----------------
   ;; org-level-N does NOT auto-inherit outline-N — org defines its own
   ;; faces. Inherit explicitly so both stay in sync with the rainbow above.
   `(org-level-1                      ((t (:inherit outline-1))))
   `(org-level-2                      ((t (:inherit outline-2))))
   `(org-level-3                      ((t (:inherit outline-3))))
   `(org-level-4                      ((t (:inherit outline-4))))
   `(org-level-5                      ((t (:inherit outline-5))))
   `(org-level-6                      ((t (:inherit outline-6))))
   `(org-level-7                      ((t (:inherit outline-7))))
   `(org-level-8                      ((t (:inherit outline-8))))

   `(org-hide                         ((t (:foreground ,bg))))           ; hide leading stars / indentation chars
   `(org-indent                       ((t (:inherit org-hide))))
   `(org-ellipsis                     ((t (:foreground ,comment :underline nil))))
   `(org-column                       ((t (:background ,bg-highlight))))
   `(org-column-title                 ((t (:background ,bg-highlight :weight bold :underline t))))
   `(org-headline-done                ((t (:foreground ,comment))))
   `(org-headline-todo                ((t (:foreground ,red :weight bold))))
   `(org-todo                         ((t (:foreground ,red :weight bold))))
   `(org-done                         ((t (:foreground ,green1 :weight bold))))
   `(org-priority                     ((t (:foreground ,yellow))))
   `(org-tag                          ((t (:foreground ,magenta))))
   `(org-date                         ((t (:foreground ,teal :underline t))))
   `(org-deadline-announce            ((t (:foreground ,red1))))
   `(org-scheduled                    ((t (:foreground ,green1))))
   `(org-scheduled-today              ((t (:foreground ,blue :weight bold))))
   `(org-scheduled-previously         ((t (:foreground ,orange))))
   `(org-upcoming-deadline            ((t (:foreground ,orange))))
   `(org-upcoming-distant-deadline    ((t (:foreground ,magenta))))
   `(org-imminent-deadline            ((t (:foreground ,red :weight bold))))
   `(org-warning                      ((t (:foreground ,warning :weight bold))))
   `(org-document-title               ((t (:foreground ,blue :weight bold :height 1.2))))
   `(org-document-info                ((t (:foreground ,blue1))))
   `(org-document-info-keyword        ((t (:foreground ,comment))))
   `(org-link                         ((t (:foreground ,teal :underline t))))
   `(org-code                         ((t (:foreground ,blue :background ,terminal-black))))
   `(org-verbatim                     ((t (:foreground ,green :background ,terminal-black))))
   `(org-block                        ((t (:background ,bg-dark :extend t))))
   `(org-block-begin-line             ((t (:foreground ,comment :background ,bg-dark :extend t))))
   `(org-block-end-line               ((t (:foreground ,comment :background ,bg-dark :extend t))))
   `(org-quote                        ((t (:slant italic :foreground ,fg-dark))))
   `(org-meta-line                    ((t (:foreground ,comment))))
   `(org-special-keyword              ((t (:foreground ,magenta))))
   `(org-drawer                       ((t (:foreground ,comment))))
   `(org-property-value               ((t (:foreground ,fg-dark))))
   `(org-checkbox                     ((t (:foreground ,green1 :weight bold))))
   `(org-checkbox-statistics-done     ((t (:foreground ,green1))))
   `(org-checkbox-statistics-todo     ((t (:foreground ,blue))))
   `(org-table                        ((t (:foreground ,fg-dark))))
   `(org-table-header                 ((t (:foreground ,fg-dark :weight bold))))
   `(org-formula                      ((t (:foreground ,orange))))
   `(org-footnote                     ((t (:foreground ,magenta :underline t))))
   `(org-target                       ((t (:underline t))))
   `(org-time-grid                    ((t (:foreground ,dark5))))
   `(org-latex-and-related            ((t (:foreground ,cyan))))
   `(org-sexp-date                    ((t (:foreground ,cyan))))
   `(org-mode-line-clock              ((t (:foreground ,fg-dark))))
   `(org-mode-line-clock-overrun      ((t (:foreground ,red :weight bold))))
   `(org-dispatcher-highlight         ((t (:foreground ,blue :weight bold))))
   ;; agenda
   `(org-agenda-date                  ((t (:foreground ,cyan))))
   `(org-agenda-date-today            ((t (:foreground ,blue :weight bold :slant italic))))
   `(org-agenda-date-weekend          ((t (:foreground ,comment))))
   `(org-agenda-date-weekend-today    ((t (:foreground ,comment :weight bold))))
   `(org-agenda-structure             ((t (:foreground ,magenta :weight bold))))
   `(org-agenda-current-time          ((t (:foreground ,cyan))))
   `(org-agenda-done                  ((t (:foreground ,green1))))
   `(org-agenda-dimmed-todo-face      ((t (:foreground ,comment))))
   `(org-agenda-clocking              ((t (:background ,bg-highlight :extend t))))

   ;; ---------------- markdown mode ----------------
   ;; headline rainbow — same per-level colors as org-level-N
   `(markdown-header-face-1           ((t (:foreground ,rb1-fg :background ,rb1-bg :weight bold))))
   `(markdown-header-face-2           ((t (:foreground ,rb2-fg :background ,rb2-bg :weight bold))))
   `(markdown-header-face-3           ((t (:foreground ,rb3-fg :background ,rb3-bg :weight bold))))
   `(markdown-header-face-4           ((t (:foreground ,rb4-fg :background ,rb4-bg :weight bold))))
   `(markdown-header-face-5           ((t (:foreground ,rb5-fg :background ,rb5-bg :weight bold))))
   `(markdown-header-face-6           ((t (:foreground ,rb6-fg :background ,rb6-bg :weight bold))))
   `(markdown-header-face-7           ((t (:foreground ,rb7-fg :background ,rb7-bg :weight bold))))
   `(markdown-header-face-8           ((t (:foreground ,rb8-fg :background ,rb8-bg :weight bold))))
   `(markdown-header-rule             ((t (:foreground ,orange))))
   `(markdown-hr                      ((t (:foreground ,orange))))
   `(markdown-url                     ((t (:foreground ,teal :underline t))))
   `(markdown-link-text               ((t (:foreground ,teal))))
   `(markdown-link                    ((t (:foreground ,teal))))
   `(markdown-inline-code-face        ((t (:foreground ,blue :background ,terminal-black))))
   `(markdown-pre-face                ((t (:background ,bg-dark :extend t))))
   `(markdown-code-face               ((t (:background ,bg-dark))))
   `(markdown-language-keyword-face   ((t (:foreground ,magenta))))
   `(markdown-language-id             ((t (:foreground ,magenta))))
   `(markdown-list-face               ((t (:foreground ,orange :weight bold))))
   `(markdown-markup-face             ((t (:foreground ,blue5))))
   `(markdown-bold-face               ((t (:weight bold :foreground ,fg))))
   `(markdown-italic-face             ((t (:slant italic :foreground ,fg))))
   `(markdown-strike-through-face     ((t (:strike-through t :foreground ,comment))))
   `(markdown-blockquote-face         ((t (:slant italic :foreground ,fg-dark))))
   `(markdown-reference-face          ((t (:foreground ,magenta))))
   `(markdown-footnote-marker-face    ((t (:foreground ,magenta))))
   `(markdown-missing-link-face       ((t (:foreground ,red))))
   `(markdown-gfm-checkbox-face       ((t (:foreground ,green1))))
   `(markdown-html-entity-face        ((t (:foreground ,purple))))

   ;; ---------------- treesit (built-in) ----------------
   `(treesit-face                     ((t (:foreground ,fg))))
   `(tree-sitter-hl-face              ((t (:foreground ,fg))))
   `(tree-sitter-hl-face:property     ((t (:foreground ,green1))))
   `(tree-sitter-hl-face:string       ((t (:foreground ,green))))
   `(tree-sitter-hl-face:constant     ((t (:foreground ,orange))))
   `(tree-sitter-hl-face:number       ((t (:foreground ,orange))))
   `(tree-sitter-hl-face:keyword      ((t (:foreground ,purple))))
   `(tree-sitter-hl-face:function     ((t (:foreground ,blue))))
   `(tree-sitter-hl-face:type         ((t (:foreground ,blue1))))
   `(tree-sitter-hl-face:variable     ((t (:foreground ,fg))))
   `(tree-sitter-hl-face:operator     ((t (:foreground ,blue5))))
   `(tree-sitter-hl-face:comment      ((t (:foreground ,comment :italic t))))
   `(tree-sitter-hl-face:punctuation  ((t (:foreground ,fg-dark))))
   `(tree-sitter-hl-face:tag          ((t (:foreground ,red))))
   `(tree-sitter-hl-face:attribute    ((t (:foreground ,green1))))
   `(tree-sitter-hl-face:constructor  ((t (:foreground ,magenta))))

   `(font-lock-number-face            ((t (:foreground ,orange))))
   `(font-lock-type-builtin-face      ((t (:foreground ,blue1))))
   `(font-lock-variable-builtin-face  ((t (:foreground ,red))))
   `(font-lock-constant-variable-face ((t (:foreground ,orange))))
   `(font-lock-builtin-constant-face  ((t (:foreground ,orange))))

   ;; ---------------- ansi / term colors ----------------
   `(ansi-color-black                 ((t (:foreground ,black :background ,black))))
   `(ansi-color-red                   ((t (:foreground ,red :background ,red))))
   `(ansi-color-green                 ((t (:foreground ,green :background ,green))))
   `(ansi-color-yellow                ((t (:foreground ,yellow :background ,yellow))))
   `(ansi-color-blue                  ((t (:foreground ,blue :background ,blue))))
   `(ansi-color-magenta               ((t (:foreground ,magenta :background ,magenta))))
   `(ansi-color-cyan                  ((t (:foreground ,cyan :background ,cyan))))
   `(ansi-color-white                 ((t (:foreground ,fg-dark :background ,fg-dark))))
   `(ansi-color-bright-black          ((t (:foreground ,terminal-black :background ,terminal-black))))
   `(ansi-color-bright-red            ((t (:foreground ,red :background ,red))))
   `(ansi-color-bright-green          ((t (:foreground ,green :background ,green))))
   `(ansi-color-bright-yellow         ((t (:foreground ,yellow :background ,yellow))))
   `(ansi-color-bright-blue           ((t (:foreground ,blue :background ,blue))))
   `(ansi-color-bright-magenta        ((t (:foreground ,magenta :background ,magenta))))
   `(ansi-color-bright-cyan           ((t (:foreground ,cyan :background ,cyan))))
   `(ansi-color-bright-white          ((t (:foreground ,fg :background ,fg))))
   `(term-color-black                 ((t (:foreground ,black :background ,black))))
   `(term-color-red                   ((t (:foreground ,red :background ,red))))
   `(term-color-green                 ((t (:foreground ,green :background ,green))))
   `(term-color-yellow                ((t (:foreground ,yellow :background ,yellow))))
   `(term-color-blue                  ((t (:foreground ,blue :background ,blue))))
   `(term-color-magenta               ((t (:foreground ,magenta :background ,magenta))))
   `(term-color-cyan                  ((t (:foreground ,cyan :background ,cyan))))
   `(term-color-white                 ((t (:foreground ,fg-dark :background ,fg-dark))))

   ;; ---------------- misc ----------------
   `(buffer-menu-buffer               ((t (:foreground ,blue :weight bold))))
   `(custom-variable-tag              ((t (:foreground ,blue))))
   `(custom-group-tag                 ((t (:foreground ,blue))))
   `(custom-state                     ((t (:foreground ,green1))))
   `(widget-field                     ((t (:background ,bg-highlight :foreground ,fg))))
   `(widget-button                    ((t (:foreground ,blue :weight bold))))
   `(menu                             ((t (:foreground ,fg :background ,bg))))
   `(scroll-bar                       ((t (:foreground ,fg-gutter :background ,bg))))
   `(tool-bar                         ((t (:foreground ,fg :background ,bg-dark))))
   `(escape-glyph                     ((t (:foreground ,magenta))))
   `(nobreak-space                    ((t (:foreground ,magenta :underline t))))
   `(homoglyph                        ((t (:foreground ,magenta))))))

;; --- terminal color variables (mirrors g:terminal_color_*) ----------------
(let ((c '((0 . "#1b1d2b") (1 . "#ff757f") (2 . "#c3e88d") (3 . "#ffc777")
           (4 . "#82aaff") (5 . "#c099ff") (6 . "#86e1fc") (7 . "#828bb8")
           (8 . "#444a73") (9 . "#ff757f") (10 . "#c3e88d") (11 . "#ffc777")
           (12 . "#82aaff") (13 . "#c099ff") (14 . "#86e1fc") (15 . "#c8d3f5"))))
  (dolist (pair c)
    (set (intern (format "ansi-term-color-vector[%d]" (car pair))) (cdr pair))))

;;;###autoload
(when (and load-file-name
           (boundp 'custom-theme-load-path))
  (add-to-list 'custom-theme-load-path
               (file-name-as-directory (file-name-directory load-file-name))))

(provide-theme 'tokyonight-moon)

;;; tokyonight-moon-theme.el ends here
