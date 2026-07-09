;;; eshell-setup.el --- Eshell configuration -*- lexical-binding: t; -*-
;;;
;;; Centralizes eshell customization. More will be added here over time
;;; (aliases, prompt, plan-files, visual commands, etc.).
;;;
;;; Currently just ensures that meow starts in insert state in eshell
;;; buffers, so keystrokes go straight to the shell prompt.  This mirrors
;;; the `meow-mode-state-list' entry for ghostel-mode in terminal.el.

;; meow is installed by package.el at runtime; it is not on `load-path'
;; during batch compilation, so tell the byte compiler about the variable.
(defvar meow-mode-state-list)

;; Start new eshell buffers in meow insert (keys go to the prompt).
;; meow's own buffer init (`meow--enable') calls `meow--mode-get-state',
;; which consults this alist — forcing the state in a hook instead gets
;; reset by `meow--enable'.
(with-eval-after-load 'meow
  (add-to-list 'meow-mode-state-list '(eshell-mode . insert)))

(provide 'eshell-setup)
;;; eshell-setup.el ends here
