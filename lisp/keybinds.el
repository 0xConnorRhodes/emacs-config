;;; keybinds.el --- Keybindings (mostly Meow) -*- lexical-binding: t; -*-

;; Tell the byte/native compiler about meow's functions and variables without
;; requiring meow at compile time (it is installed by elpaca into a directory
;; that is not on `load-path' during batch compilation). The actual runtime
;; load is driven by the (use-package meow :demand t) form below.
(declare-function meow-motion-define-key  "meow-helpers")
(declare-function meow-leader-define-key  "meow-helpers")
(declare-function meow-normal-define-key  "meow-helpers")
(declare-function meow-global-mode        "meow-core")
(declare-function meow-thing-register     "meow-thing")
(defvar meow-cheatsheet-layout)
(defvar meow-cheatsheet-layout-qwerty)
(defvar meow-char-thing-table)
(defvar meow-use-clipboard)

(defun cr/find-note ()
  "Pick a file in ~/notes and visit it as a buffer."
  (interactive)
  (let ((default-directory (expand-file-name "~/notes/")))
    (call-interactively #'find-file)))

;; Cmd+, opens the notes picker from anywhere, in any mode.
(global-set-key (kbd "s-,") #'cr/find-note)

(defun my-toggle-case-region (beg end)
  "Invert the case of the characters in the active region.
With no active region, toggle the character under point and advance (vim-style)."
  (interactive
   (if (use-region-p)
       (list (region-beginning) (region-end))
     (list (point) (min (1+ (point)) (point-max)))))
  (let* ((single (= beg (1- end)))
         (str (buffer-substring beg end)))
    (delete-region beg end)
    (insert
     (mapconcat (lambda (c)
                  (let ((char-string (char-to-string c)))
                    (if (string= char-string (upcase char-string))
                        (downcase char-string)
                      (upcase char-string))))
                str ""))
    (when single
      (forward-char -1))))

(defun meow-setup ()
  (setq meow-cheatsheet-layout meow-cheatsheet-layout-qwerty)

  ;; --- Default meow qwerty bindings ---
  (meow-motion-define-key
   '("j" . meow-next)
   '("k" . meow-prev)
   '("<escape>" . ignore))
  (meow-leader-define-key
   ;; Use SPC (0-9) for digit arguments.
   '("1" . meow-digit-argument)
   '("2" . meow-digit-argument)
   '("3" . meow-digit-argument)
   '("4" . meow-digit-argument)
   '("5" . meow-digit-argument)
   '("6" . meow-digit-argument)
   '("7" . meow-digit-argument)
   '("8" . meow-digit-argument)
   '("9" . meow-digit-argument)
   '("0" . meow-digit-argument)
   '("/" . meow-keypad-describe-key)
   '("?" . meow-cheatsheet))
  (meow-normal-define-key
   '("0" . meow-expand-0)
   '("9" . meow-expand-9)
   '("8" . meow-expand-8)
   '("7" . meow-expand-7)
   '("6" . meow-expand-6)
   '("5" . meow-expand-5)
   '("4" . meow-expand-4)
   '("3" . meow-expand-3)
   '("2" . meow-expand-2)
   '("1" . meow-expand-1)
   '("-" . negative-argument)
   '(";" . meow-reverse)
   '("," . meow-inner-of-thing)
   '("." . meow-bounds-of-thing)
   '("[" . meow-beginning-of-thing)
   '("]" . meow-end-of-thing)
   '("a" . meow-append)
   '("A" . meow-open-below)
   '("b" . meow-back-word)
   '("B" . meow-back-symbol)
   '("c" . meow-change)
   '("d" . meow-delete)
   '("D" . meow-backward-delete)
   '("e" . meow-next-word)
   '("E" . meow-next-symbol)
   '("f" . meow-find)
   '("g" . meow-cancel-selection)
   '("G" . meow-grab)
   '("h" . meow-left)
   '("H" . meow-left-expand)
   '("i" . meow-insert)
   '("I" . meow-open-above)
   '("j" . meow-next)
   '("J" . meow-next-expand)
   '("k" . meow-prev)
   '("K" . meow-prev-expand)
   '("l" . meow-right)
   '("L" . meow-right-expand)
   '("m" . meow-join)
   '("n" . meow-search)
   '("o" . meow-block)
   '("O" . meow-to-block)
   '("p" . meow-yank)
   '("q" . meow-quit)
   '("Q" . meow-goto-line)
   '("r" . meow-replace)
   '("R" . meow-swap-grab)
   '("s" . meow-kill)
   '("t" . meow-till)
   '("u" . meow-undo)
   '("U" . meow-undo-in-selection)
   '("v" . meow-visit)
   '("w" . meow-mark-word)
   '("W" . meow-mark-symbol)
   '("x" . meow-line)
   '("X" . meow-goto-line)
   '("y" . meow-save)
   '("Y" . meow-sync-grab)
   '("z" . meow-pop-selection)
   '("'" . repeat)
   '("<escape>" . ignore))

   ;; --- Custom keybinds ---
  (meow-normal-define-key
   '("~" . my-toggle-case-region)
   '(":" . execute-extended-command)
   ;; From https://joshblais.com/blog/meow-in-emacs/ (non-conflicting)
   '("*" . meow-visit)
   '("%" . meow-block)
   '("^" . back-to-indentation)
   '("C" . (lambda () (interactive) (meow-kill) (meow-insert)))
   '("M" . meow-mark-symbol)
   '("N" . meow-next-expand)
   '("@" . kmacro-end-or-call-macro)
   '("S" . meow-pop-selection)
   '("V" . meow-visit))

  ;; Leader keys from https://joshblais.com/blog/meow-in-emacs/
  ;; (built-in commands only; package-dependent binds omitted)
  (meow-leader-define-key
   '("." . find-file)
   '("SPC" . project-find-file)
   '("p R" . project-query-replace-regexp)
   '("w v" . split-window-right)
   '("w s" . split-window-below)
    '("w d" . delete-window)
    '("b d" . (lambda () (interactive) (kill-buffer (current-buffer))))
   '("b l" . (lambda () (interactive) (switch-to-buffer nil)))
   '("b b" . switch-to-buffer)
   '("b n" . next-buffer)
   '("b i" . ibuffer)
   '("b m" . bookmark-set)
   '("b P" . bookmark-save)
   '("b D" . bookmark-delete)
   '("RET" . bookmark-jump)
   '("o b" . browse-url-of-file)
    '("C" . org-capture)
    '("e w" . eww))

  ;; Motion keys from https://joshblais.com/blog/meow-in-emacs/
  (meow-motion-define-key
   '("W" . meow-next-word)
   '("^" . back-to-indentation)
   '("L" . (lambda () (interactive) (meow-line 1) (meow-reverse)))
   '("l" . meow-line)
   '("M" . meow-mark-symbol)
   '("v" . meow-search)
   '("V" . meow-visit)
   '("%" . meow-block)
   '(";" . meow-reverse)
   '("[" . meow-beginning-of-thing)
   '("]" . meow-end-of-thing)
   '("g" . meow-cancel-selection))
  (define-key key-translation-map (kbd "s-k") (kbd "<escape>")))

(use-package meow
  :demand t
  :config
  ;; meow-save (y) / meow-kill (s) by default only touch the kill-ring:
  ;; meow-save binds `select-enable-clipboard' to `meow-use-clipboard'
  ;; around `kill-ring-save', and this var defaults to nil.  Set it t so
  ;; yanks/copies also land on the system clipboard (kill-ring stays in
  ;; sync with the pasteboard).
  (setq meow-use-clipboard t)
  (meow-setup)
  (meow-global-mode 1)
  ;; Text-object types for quote/angle selection (from joshblais.com/blog/meow-in-emacs/)
  (meow-thing-register 'angle
                       '(regexp "<" ">")
                       '(regexp "<" ">"))
  (meow-thing-register 'double-quote
                       '(regexp "\"" "\"")
                       '(regexp "\"" "\""))
  (meow-thing-register 'single-quote
                       '(regexp "'" "'")
                       '(regexp "'" "'"))
  (meow-thing-register 'backtick
                       '(regexp "`" "`")
                       '(regexp "`" "`"))
  (setq meow-char-thing-table
        '((?\( . round)
          (?\[ . square)
          (?\{ . curly)
          (?\< . angle)
          (?\" . double-quote)
          (?\' . single-quote)
          (?\` . backtick)
          (?e . symbol)
          (?w . window)
          (?b . buffer)
          (?p . paragraph)
          (?l . line)
          (?d . defun))))

(provide 'keybinds)
