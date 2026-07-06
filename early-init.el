;; Disable the menu bar
(menu-bar-mode -1)

;; Remove the title bar and force square corners
(add-to-list 'default-frame-alist '(undecorated . t))

;; Built-in fallback theme — switched to tokyonight-moon in init.el
;; once elpaca has installed tokyonight-themes.
(load-theme 'modus-vivendi t)
