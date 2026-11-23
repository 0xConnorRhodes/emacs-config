;;; keybinds.el --- Keybindings (mostly Meow) -*- lexical-binding: t; -*-

;; Tell the byte/native compiler about meow's functions and variables without
;; requiring meow at compile time (it is installed by package.el into a directory
;; that is not on `load-path' during batch compilation). The actual runtime
;; load is driven by the (use-package meow :demand t) form below.
(declare-function meow-motion-define-key  "meow-helpers")
(declare-function meow-leader-define-key  "meow-helpers")
(declare-function meow-normal-define-key  "meow-helpers")
(declare-function meow-setup-indicator    "meow-helpers")
(declare-function meow-global-mode        "meow-core")
(declare-function meow-thing-register     "meow-thing")
;; Ergonomic helper commands (see issue #506) call into these meow
;; internals; declare them so byte-compilation is warning-free.
(declare-function meow-mark-word          "meow-command")
(declare-function meow-mark-symbol        "meow-command")
(declare-function meow-pop-selection      "meow-command")
(declare-function meow--cancel-selection  "meow-command")
(declare-function meow--make-selection    "meow-command")
(declare-function meow--select            "meow-command")
(declare-function meow-line               "meow-command")
(declare-function meow-next               "meow-command")
(declare-function meow-prev               "meow-command")
(declare-function meow-next-expand        "meow-command")
(declare-function meow-prev-expand        "meow-command")
(declare-function meow-next-word          "meow-command")
(declare-function meow-back-word          "meow-command")
(declare-function meow-next-symbol        "meow-command")
(declare-function meow-back-symbol        "meow-command")
(declare-function meow-end-of-thing       "meow-command")
(declare-function meow--selection-type    "meow-util")
(declare-function meow--maybe-highlight-num-positions "meow-visual")
(declare-function meow-change             "meow-command")
(declare-function meow-save               "meow-command")
(declare-function meow-yank               "meow-command")
(declare-function meow-yank-pop           "meow-command")
(declare-function meow-reverse            "meow-command")
(declare-function meow-start-kmacro       "meow-command")
(declare-function meow-end-kmacro         "meow-command")
(declare-function meow-escape-or-normal-modal "meow-command")
(declare-function meow-pop-to-mark      "meow-command")
(declare-function meow-unpop-to-mark     "meow-command")
(declare-function meow-keypad              "meow-keypad")
(declare-function eldoc-doc-buffer        "eldoc")
(declare-function browsel-gemini-send     "browsel-gemini" (url))
(declare-function me/s2-insert-clipboard-image "s2-storage")
;; Motion-state ijkl dispatchers (defined in dired-setup.el, loaded first).
(declare-function me/motion-enter          "dired-setup")
(declare-function me/motion-up             "dired-setup")
(declare-function me/motion-revert         "dired-setup")
(declare-function me/motion-mark           "dired-setup")
(defvar meow-cheatsheet-layout)
(defvar meow-cheatsheet-layout-qwerty)
(defvar meow-char-thing-table)
(defvar meow-replace-state-name-list)
(defvar meow-use-clipboard)
(defvar meow-use-cursor-position-hack)
(defvar meow-selection-command-fallback)
(defvar meow-keypad-meta-prefix)
(defvar meow-expand-exclude-mode-list)
(defvar meow-normal-state-keymap)
(defvar meow-motion-state-keymap)
(defvar meow-insert-state-keymap)
(defvar eldoc--doc-buffer)
(defvar defining-kbd-macro)

(defun me/find-note--files (dir)
  "Return every file under DIR, relative to DIR (fzf-style flat list).
Uses fd when available (fast, skips hidden + gitignored files), else
falls back to `directory-files-recursively' minus dotfiles/dotdirs."
  (if (executable-find "fd")
      (let ((default-directory dir))
        (process-lines "fd" "--type" "f" "--color" "never"))
    (seq-remove (lambda (f) (string-match-p "\\(?:\\`\\|/\\)\\." f))
                (mapcar (lambda (f) (file-relative-name f dir))
                        (directory-files-recursively dir "")))))

(defun me/find-note ()
  "Fuzzy-pick any file anywhere under the notes vault ($NOTES_DIR).
Unlike `find-file', candidates are the whole tree flattened, so typing
\"scott\" from the vault root matches resources/people/example-person.org.
Matching is orderless (space-separated fuzzy terms, see
completion-setup.el).  To create a new file, type its path and accept
the raw input with M-RET (`vertico-exit-input').  Category is
`project-file', not `file', so the `file' override (basic first)
in completion-setup.el doesn't prefix-match before orderless."
  (interactive)
  (let* ((dir (file-name-as-directory
               (expand-file-name (or (getenv "NOTES_DIR") "~/notes"))))
         (files (me/find-note--files dir))
         (choice (completing-read
                  "Note: "
                  (lambda (str pred action)
                    (if (eq action 'metadata)
                        '(metadata (category . project-file))
                      (complete-with-action action files str pred))))))
    (find-file (expand-file-name choice dir))))

(defun me/half-page-up ()
  "Scroll up by half a window (vim-style C-u)."
  (interactive)
  (scroll-down-command (/ (window-body-height) 2)))

(defun me/half-page-down ()
  "Scroll down by half a window (vim-style C-d)."
  (interactive)
  (scroll-up-command (/ (window-body-height) 2)))

;; Cmd+m opens the notes picker; Cmd+i / Cmd+, scroll half a page up / down
;; (mirrors the ijkl movement keys). Cmd+k is disabled in meow — see the
;; direct state-keymap binding at the bottom of `meow-setup'.
(global-set-key (kbd "s-m") #'me/find-note)
(global-set-key (kbd "s-i") #'me/half-page-up)
(global-set-key (kbd "s-j") #'me/half-page-down)

;; Cmd+up / Cmd+down jump to the top / bottom of the buffer.  Both push
;; the mark, so `C-u C-SPC' (or Cmd+/ below) jumps back to where point
;; was.
(global-set-key (kbd "s-<up>") #'beginning-of-buffer)
(global-set-key (kbd "s-<down>") #'end-of-buffer)

;; Cmd+/ jumps back through the mark ring (repeat to keep going back).
;; Meow's version needs no prefix arg, unlike `C-u C-SPC'.
(global-set-key (kbd "s-/") #'meow-pop-to-mark)

;; Cmd+u / Cmd+o cycle to previous / next buffer, skipping `*Messages*'
;; (and anything else named in `me/cycle-skip-buffer-names').
(defvar me/cycle-skip-buffer-names '("*Messages*")
  "Buffer names that `me/previous-buffer'/`me/next-buffer' jump over.")

(defun me/cycle-buffer--skip-p ()
  "Return non-nil if the current buffer should be skipped during cycling."
  (member (buffer-name) me/cycle-skip-buffer-names))

(defun me/previous-buffer (&optional arg)
  "Switch to the ARGth previous buffer, skipping `*Messages*'.
Calls `previous-buffer' ARG times (default 1); any buffer whose name
is in `me/cycle-skip-buffer-names' is passed over."
  (interactive "p")
  (let ((guard (length (buffer-list))))
    (dotimes (_ (max 1 (prefix-numeric-value arg)))
      (previous-buffer)
      (while (and (me/cycle-buffer--skip-p) (> guard 0))
        (previous-buffer)
        (setq guard (1- guard))))))

(defun me/next-buffer (&optional arg)
  "Switch to the ARGth next buffer, skipping `*Messages*'.
Calls `next-buffer' ARG times (default 1); any buffer whose name
is in `me/cycle-skip-buffer-names' is passed over."
  (interactive "p")
  (let ((guard (length (buffer-list))))
    (dotimes (_ (max 1 (prefix-numeric-value arg)))
      (next-buffer)
      (while (and (me/cycle-buffer--skip-p) (> guard 0))
        (next-buffer)
        (setq guard (1- guard))))))

(global-set-key (kbd "s-u") #'me/previous-buffer)
(global-set-key (kbd "s-o") #'me/next-buffer)

;; Cmd+Shift+u / Cmd+Shift+o cycle to previous / next workspace tab,
;; mirroring the lowercase buffer-cycling bindings above.  Bound here
;; (not in sessions-setup.el) so they sit next to their buffer twins.
(global-set-key (kbd "s-U") #'tab-previous)
(global-set-key (kbd "s-O") #'tab-next)

;; NS-only (Emacs 31+): whether the click that activates an unfocused
;; frame is also delivered to Emacs as a mouse-1 event.  defvar'd here to
;; silence the free-variable warning on builds that lack it (Emacs <= 30).
(defvar ns-click-through)
(defvar ns-function-modifier)
(defvar ns-use-native-fullscreen)

;; Globe/Fn + f toggles native macOS fullscreen (the green-button style).
;; The NS port maps the Globe key to an Emacs modifier via
;; `ns-function-modifier'; Hyper (`H-') is the usual choice.  Fn still
;; works as the multimedia-key modifier on the function row (e.g. Fn+F1 for
;; brightness).  `toggle-frame-fullscreen' respects `ns-use-native-fullscreen'.
(when (eq system-type 'darwin)
  (setq ns-function-modifier 'hyper)
  (setq ns-use-native-fullscreen t)
  (global-set-key (kbd "H-f") #'toggle-frame-fullscreen)
  ;; One click on an unfocused frame should both focus Emacs AND move
  ;; point to the clicked spot in the clicked window, like other macOS
  ;; apps.  Emacs 31+ does this by default; this guards against a future
  ;; default flip.  On Emacs <= 30 the option doesn't exist and the first
  ;; click is eaten by the OS (see
  ;; learnings/macos-activation-click-needs-emacs-31.md).
  (when (boundp 'ns-click-through)
    (setq ns-click-through t)))

;; Cmd+c / Cmd+x / Cmd+v = standard macOS copy / cut / paste.  These plain
;; Emacs commands need an active region for copy/cut.  They are also installed
;; into the meow state keymaps in `meow-setup' — a plain `global-set-key' is
;; swallowed by meow's normal/keypad/beacon state keymaps (which use
;; `suppress-keymap'), so without the state-keymap bindings Cmd+c/x/v would do
;; nothing in normal state.  See
;; learnings/meow-state-keymaps-swallow-unbound-keys.md.
(global-set-key (kbd "s-c") #'kill-ring-save)
(global-set-key (kbd "s-x") #'kill-region)
(global-set-key (kbd "s-v") #'yank)
;; Cmd+Shift+V = paste a clipboard FILE or image to S2, inserting an org
;; link (see s2-storage.el). Also installed into each meow state keymap below.
(global-set-key (kbd "s-V") #'me/s2-insert-clipboard-image)

(defun me/toggle-case-region (beg end)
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

;;; --- Custom additions to meow (personal helper commands) ---------------
;;; Everything below (through `meow-eldoc') is custom code I've layered on
;;; top of meow — not part of the upstream package. They adapt ideas from
;;; https://github.com/meow-edit/meow/issues/506 and give the layout its
;;; value-add over vanilla meow: word/symbol expansion on a single key,
;;; line-mark on `A' with up/down extending by whole lines, vim-style
;;; line yank, smart reverse, smart yank/pop, kmacro toggle, etc.
(require 'subr-x)                       ; string-trim-right

(defun meow-word ()
  "Expand word/symbol under cursor.
On first press selects the current word; on the second press expands
to the whole symbol.  Replaces having separate `meow-mark-word' and
`meow-mark-symbol' keys."
  (interactive)
  (if (and (use-region-p)
           (equal (car (region-bounds))
                  (bounds-of-thing-at-point 'word)))
      (meow-mark-symbol 1)
    (progn
      (when (and (mark)
                 (equal (car (region-bounds))
                        (bounds-of-thing-at-point 'symbol)))
        (meow-pop-selection))
      (meow-mark-word 1))))

(defun meow-mark-line ()
  "Select the current line as an expandable line selection.

Analogous to `meow-word': the whole line is marked, then moving
up/down (`meow-prev-dwim'/`meow-next-dwim' and their expand
variants) extends or shrinks the selection by whole lines."
  (interactive)
  (meow-line 1))

(defun meow-line-selection-p ()
  "Return non-nil if the current meow selection is line-wise.

True for both `(expand . line)' (from `meow-line' / `meow-mark-line')
and `(select . line)'.  The number hints after those commands run
`meow-expand', which uses `meow-expand-selection-type' (default
`select') and so drops the expandable type.  `i'/`k' still treat
that as the same sticky line mark as `A'."
  (eq (cdr-safe (meow--selection-type)) 'line))

(defun meow-line-extend (n)
  "Move N lines (negative = up), keeping a whole-line selection.
The originally marked line stays anchored; moving back toward it
shrinks, moving past it grows the selection the other way."
  (interactive "p")
  (unless (meow-line-selection-p)
    (meow-line 1))
  (let* ((anchor (mark t))
         (anchor-bol (save-excursion
                       (goto-char anchor)
                       (line-beginning-position)))
         (anchor-eol (save-excursion
                       (goto-char anchor)
                       (line-end-position))))
    (forward-line n)
    (let* ((going-down (>= (line-beginning-position) anchor-bol))
           (new-mark (if going-down anchor-bol anchor-eol))
           (new-point (if going-down (line-end-position)
                        (line-beginning-position))))
      (thread-first
        (meow--make-selection '(expand . line) new-mark new-point)
        (meow--select t))
      (meow--maybe-highlight-num-positions
       '(meow--backward-line-1 . meow--forward-line-1)))))

(defun meow-next-dwim (arg)
  "Move to the next line, or extend a line selection downward.
When the current selection is line-wise (`meow-line-selection-p'),
keep whole lines selected.  Otherwise behaves as `meow-next'."
  (interactive "P")
  (if (meow-line-selection-p)
      (meow-line-extend (prefix-numeric-value arg))
    (meow-next arg)))

(defun meow-prev-dwim (arg)
  "Move to the previous line, or extend a line selection upward.
When the current selection is line-wise (`meow-line-selection-p'),
keep whole lines selected.  Otherwise behaves as `meow-prev'."
  (interactive "P")
  (if (meow-line-selection-p)
      (meow-line-extend (- (prefix-numeric-value arg)))
    (meow-prev arg)))

(defun meow-next-expand-dwim (arg)
  "Like `meow-next-expand', unless a line is selected.

Lowercase `k' (`meow-next-dwim') keeps a line selection sticky.
This command cancels that selection and moves down."
  (interactive "P")
  (if (meow-line-selection-p)
      (meow-next arg)
    (meow-next-expand arg)))

(defun meow-prev-expand-dwim (arg)
  "Like `meow-prev-expand', unless a line is selected.

Lowercase `i' (`meow-prev-dwim') keeps a line selection sticky.
This command cancels that selection and moves up."
  (interactive "P")
  (if (meow-line-selection-p)
      (meow-prev arg)
    (meow-prev-expand arg)))

(defun meow-kill-line ()
  "Kill till the end of line, respecting `meow-use-clipboard'."
  (interactive)
  (let ((select-enable-clipboard meow-use-clipboard))
    (kill-line)))

(defun meow-change-line ()
  "Kill till end of line and switch to INSERT state."
  (interactive)
  (meow--cancel-selection)
  (meow-end-of-thing
   (car (rassoc 'line meow-char-thing-table)))
  (meow-change))

(defun meow-save-clipboard ()
  "Copy selection explicitly to the system clipboard."
  (interactive)
  (let ((meow-use-clipboard t))
    (meow-save)))

(defvar meow--trim-yank nil
  "Dynamically bound by `meow-yank-dwim' to trim trailing newlines.")

(defun meow-insert-for-yank-advice (orig-fn str)
  "Advice for `insert-for-yank' to correctly insert whole-line yanks.
When `meow--trim-yank' is non-nil, trailing newlines are stripped from
STR.  Line content is inserted at the beginning of the line so that
yanking a previously killed line lands above the cursor rather than
mid-line."
  (when meow--trim-yank
    (setq str (string-trim-right str "\\n")))
  (if (and (not (eq (point) (1+ (line-end-position 0))))
           (string-match-p "^.+\\n$" str))
      (save-excursion
        (beginning-of-line)
        (funcall orig-fn str))
    (funcall orig-fn str)))

(defun meow-yank-dwim ()
  "Smart yank: trims trailing newline when yanking over a selection."
  (interactive)
  (advice-add 'insert-for-yank :around #'meow-insert-for-yank-advice)
  (if (use-region-p)
      (let ((meow--trim-yank t))
        (delete-region (region-beginning) (region-end))
        (meow-yank))
    (meow-yank))
  (advice-remove 'insert-for-yank #'meow-insert-for-yank-advice))

(defun meow-yank-pop-dwim ()
  "Smart yank-pop: trims trailing newline when yanking over a selection."
  (interactive)
  (advice-add 'insert-for-yank :around #'meow-insert-for-yank-advice)
  (if (use-region-p)
      (let ((meow--trim-yank t))
        (delete-region (region-beginning) (region-end))
        (meow-yank-pop))
    (meow-yank-pop))
  (advice-remove 'insert-for-yank #'meow-insert-for-yank-advice))

(defun meow-smart-reverse ()
  "Reverse the current selection, or begin a negative argument.
With an active region, behaves as `meow-reverse'.  Without one, acts
as `negative-argument' so that a preceding count can reverse the
direction of the next motion."
  (interactive)
  (if (use-region-p)
      (meow-reverse)
    (negative-argument nil)))

(defun meow-kmacro ()
  "Toggle recording of a keyboard macro.
Ends the current recording if one is in progress; otherwise starts one."
  (interactive)
  (if defining-kbd-macro
      (meow-end-kmacro)
    (meow-start-kmacro)))

(defun meow-eldoc ()
  "Toggle display of the eldoc documentation window."
  (interactive)
  (if (get-buffer-window eldoc--doc-buffer)
      (delete-window (get-buffer-window eldoc--doc-buffer))
    (eldoc-doc-buffer t)))

;;; --- Meow keymap configuration (cheatsheet layout + binds) -------------

(defun meow-setup ()
  (setq meow-cheatsheet-layout meow-cheatsheet-layout-qwerty)

  ;; --- Ergonomic (ijkl) layout ---
  ;; Adapted from https://github.com/meow-edit/meow/issues/506 — a
  ;; statistically-derived keymap that uses an inverted-T (ijkl) for
  ;; movement and frees up `n' and `;' as in-normal-mode prefix keys.
  ;; Motion mode (dired, proced, ...) mirrors the same up/down keys.
  (meow-motion-define-key
   '("i" . meow-prev)
   '("k" . meow-next)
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
   ;; expansion
   '("0" . meow-expand-0)
   '("1" . meow-expand-1)
   '("2" . meow-expand-2)
   '("3" . meow-expand-3)
   '("4" . meow-expand-4)
   '("5" . meow-expand-5)
   '("6" . meow-expand-6)
   '("7" . meow-expand-7)
   '("8" . meow-expand-8)
    '("9" . meow-expand-9)
    '("'" . meow-smart-reverse)

   ;; movement (inverted-T ijkl)
   '("i" . meow-prev-dwim)
   '("k" . meow-next-dwim)
   '("j" . meow-left)
   '("l" . meow-right)

   '("y" . meow-search)
   '("/" . meow-visit)

   ;; movement (expand variants)
   '("I" . meow-prev-expand-dwim)
   '("K" . meow-next-expand-dwim)
   '("J" . meow-left-expand)
   '("L" . meow-right-expand)

   ;; word/symbol motion
   '("u" . meow-back-word)
   '("U" . meow-back-symbol)
   '("o" . meow-next-word)
   '("O" . meow-next-symbol)

    ;; selection / grab
    '("a" . meow-word)
    '("A" . meow-mark-line)
     '("f" . meow-line)
     '("F" . meow-goto-line)
    '("w" . meow-block)
    '("q" . meow-join)
    '("g" . isearch-forward)
    '("G" . isearch-backward)
    '("p" . meow-cancel-selection)
    '("P" . meow-pop-selection)

    ;; find / till
    '("x" . meow-till)
    '("X" . meow-find)

    ;; thing selection
    '("," . meow-inner-of-thing)
    '("." . meow-end-of-thing)
    '("<" . meow-beginning-of-thing)
    '(">" . meow-bounds-of-thing)

    ;; editing
     '("r" . meow-kill)
     '("R" . meow-kill-line)
     '("s" . meow-change)
     '("S" . meow-change-line)
    '("t" . meow-delete)
    '("T" . meow-eldoc)
    '("c" . meow-save)
    '("C" . meow-save-clipboard)
    '("v" . meow-yank-dwim)
    '("V" . meow-yank-pop-dwim)

   ;; insert / append / open
   '("e" . meow-insert)
   '("E" . meow-open-above)
    '("d" . meow-append)
    '("D" . meow-open-below)

    ;; undo
    '("h" . undo-only)
    '("H" . undo-redo)

    ;; kmacro (toggle on m, call on M)
    '("m" . meow-kmacro)
    '("M" . kmacro-call-macro)

    ;; case
    '("N" . upcase-dwim)

    ;; open / split line
    '("b" . open-line)
    '("B" . split-line)

    ;; query-replace
    '("z" . query-replace-regexp)

    ;; rigid indent
    '("[" . indent-rigidly-left-to-tab-stop)
    '("]" . indent-rigidly-right-to-tab-stop)

    ;; n prefix — editing commands
    '("nf" . meow-comment)
    '("nm" . kmacro-edit-macro)
    '("nn" . downcase-dwim)
    '("nN" . capitalize-dwim)

    ;; ; prefix — general commands
    '(";f" . save-buffer)
    '(";F" . save-some-buffers)

    ;; ignore escape
    '("<escape>" . ignore))

  ;; --- Non-conflicting conveniences (kept from previous config) ---
  (meow-normal-define-key
   '("~" . me/toggle-case-region)
   '(":" . execute-extended-command)
   '("^" . back-to-indentation)
   '("-" . beginning-of-buffer)
   '("_" . end-of-buffer))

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
   '("b i" . me/ibuffer)
   '("b m" . bookmark-set)
   '("b P" . bookmark-save)
   '("b D" . bookmark-delete)
   '("RET" . bookmark-jump)
    '("o b" . browse-url-of-file)
        ;; magit
        '("g s" . magit-status)
        ;; browsel-gemini: send the region (or buffer) + a prompt to a
        ;; Gemini tab.  Picker asks for the gem (or `C-u' to skip and use
        ;; the default app).
        '("i h" . browsel-gemini-send)
        '("C" . org-capture)
       ;; SPC m -- notes + org TODO.  `a' opens Org's agenda dispatcher
       ;; menu (day view, TODO list, tags view, ...).  `t' changes the
       ;; headline TODO state via
       ;; Org's single-key fast-selection menu (doom-style; see
       ;; `me/org-todo'), in org buffers AND the org agenda:
       ;; `mt t' = TODO, `mt w' = WAIT, `mt s' = STRT, `mt h' = HOLD,
;; `mt d' = DONE.
       ;; `c' = meeting note, `C' = meeting note on a picked date (create
       ;; in advance; date picker first), `m' = new (quick) note, `e' = task,
       ;; `d' = daily.
       ;; `f' folds the whole buffer to top-level headings from anywhere
       ;; (`me/org-fold-all', deterministic -- unlike S-TAB cycling).
       ;; `u' is its mirror: globally unfold everything (headings,
       ;; blocks, drawers).
       '("m f" . me/org-fold-all)
       '("m u" . me/org-unfold-all)
       '("m t" . me/org-todo)
       '("m c" . me/new-meeting-note)
       '("m C" . me/new-meeting-note-on)
       '("m m" . me/new-quick-note)
       '("m e" . me/new-task)
       '("m d" . me/daily-note)
       '("m a" . org-agenda)
       ;; Narrowing/widening: `SPC n s' on a headline = `C-x n s'
       ;; (org-narrow-to-subtree), `SPC n w' = widen.  The keypad can't
       ;; spell `C-x n s' as `SPC x n s' — after the `x' start key every
       ;; key gets Control forced on, so `SPC x n' fires `C-x C-n'
       ;; (set-goal-column) and exits before `s' arrives.
       '("n s" . org-narrow-to-subtree)
       '("n w" . widen)
      '("e w" . eww))

  ;; Motion keys from https://joshblais.com/blog/meow-in-emacs/
  ;; `l'/`j' dispatch through `me/motion-enter'/`me/motion-up' so the ijkl
  ;; inverted-T acts yazi/ranger-style across motion-state modes (dired,
  ;; vplay, ...): l = descend/open, j = parent dir.  Each mode registers
  ;; its own descend/parent command in `me/motion-enter-alist' /
  ;; `me/motion-up-alist' (dired-setup.el); unregistered modes fall back
  ;; to `meow-line'/`meow-left'.
  (meow-motion-define-key
   '("W" . meow-next-word)
   '("^" . back-to-indentation)
   '("L" . (lambda () (interactive) (meow-line 1) (meow-reverse)))
   '("l" . me/motion-enter)
   '("j" . me/motion-up)
   '("M" . me/motion-mark)   ; pod marks rows; else meow-mark-symbol
   '("v" . meow-search)
   '("V" . meow-visit)
   '("%" . meow-block)
   '(";" . meow-reverse)
   '("[" . meow-beginning-of-thing)
   '("]" . meow-end-of-thing)
   '("g" . me/motion-revert))
   ;; `s-k' (Cmd-k) is bound to `kill-current-buffer' by the macOS NS port
   ;; in the global map. Binding it in each meow state keymap (which lives
   ;; in `emulation-mode-map-alists', higher precedence than the global
   ;; map) claims the key first, so Cmd-k never kills the buffer. Point it
   ;; at `meow-escape-or-normal-modal' — meow's own ESC dispatcher — so
   ;; Cmd-k behaves exactly like ESC: exit insert/keypad/minibuffer to
   ;; normal state (see learnings/meow-state-keymaps-swallow-unbound-keys.md).
    (meow-normal-define-key '("s-k" . meow-escape-or-normal-modal))
    (meow-motion-define-key '("s-k" . meow-escape-or-normal-modal))
    (define-key meow-insert-state-keymap (kbd "s-k") #'meow-escape-or-normal-modal)
    ;; Cmd+SPC in insert state opens the meow leader keymenu directly, so a
    ;; full leader key sequence (e.g. `SPC b b') is reachable without first
    ;; dropping to normal state.  `meow-keypad' is exactly what plain SPC runs
    ;; in normal/motion state; it records the current (insert) state in
    ;; `meow--keypad-previous-state', so after the leader command runs (or is
    ;; quit) meow restores insert state.  (On macOS this needs Spotlight's
    ;; Cmd+SPC shortcut cleared, or the event never reaches Emacs.)
    (define-key meow-insert-state-keymap (kbd "s-SPC") #'meow-keypad)
    ;; Cmd+c / Cmd+x / Cmd+v: install into every meow state keymap so they
    ;; survive the `suppress-keymap' swallow in normal/keypad/beacon states
    ;; (insert/motion are transparent, but binding there too is harmless and
    ;; keeps behavior uniform).  These mirror the macOS convention and
    ;; complement — do not replace — meow's own `c' (meow-save), `v'
    ;; (meow-yank-dwim), etc.
    (dolist (map (list meow-normal-state-keymap
                       meow-motion-state-keymap
                       meow-insert-state-keymap))
      (define-key map (kbd "s-c") #'kill-ring-save)
      (define-key map (kbd "s-x") #'kill-region)
      (define-key map (kbd "s-v") #'yank)
      ;; Cmd+Shift+V = paste a clipboard FILE or image to S2 and insert an
      ;; org link (me/s2-insert-clipboard-image, s2-storage.el). File/image
      ;; variant of the Cmd+v yank above; installed into every state map
      ;; for the same suppress-keymap reason.
      (define-key map (kbd "s-V") #'me/s2-insert-clipboard-image)
      ;; Cmd+up / Cmd+down: jump to top / bottom of the buffer (mirrors
      ;; the global bindings near the top of this file); installed into
      ;; every state map for the same reason as Cmd+c/x/v above.
      (define-key map (kbd "s-<up>") #'beginning-of-buffer)
      (define-key map (kbd "s-<down>") #'end-of-buffer)
      ;; Cmd+/ = jump back through the mark ring (pairs with the
      ;; Cmd+up/down jumps above); installed into every state map like
      ;; the other Cmd- keys here.
      (define-key map (kbd "s-/") #'meow-pop-to-mark))
    ;; Globe-f (H-f): same swallowing issue as Cmd+c/x/v above.
    (when (eq system-type 'darwin)
      (dolist (map (list meow-normal-state-keymap
                         meow-motion-state-keymap
                         meow-insert-state-keymap))
        (define-key map (kbd "H-f") #'toggle-frame-fullscreen))))

(use-package meow
  ;; Tracked via `:vc' (git master) rather than MELPA: the MELPA-released
  ;; tarball and the `v1.5.0' tag both predate the `meow-motion-define-key'
  ;; rename used throughout this file. `:branch "master"' overrides
  ;; package-vc's default of checking out the version-tagged commit.
  :vc (:url "https://github.com/meow-edit/meow" :branch "master" :rev :latest)
  :demand t
  :config
  ;; Vim-style "cursor sits ON a character" model.  Without this, point
  ;; stays between characters (Emacs default) so `meow-append' (our `d')
  ;; inserts BEFORE the character the block cursor is on, forcing an
  ;; extra `l' first.  With this on, `d' alone appends after the char,
  ;; matching Vim's `a'.  Meow gates several motions on this same flag
  ;; (meow-right/left-expand, redisplay highlighting) so the whole
  ;; cursor model becomes Vim-consistent.  See VIM_COMPARISON.org.
  (setq meow-use-cursor-position-hack t)
  ;; meow-save / meow-kill by default only touch the kill-ring:
  ;; meow-save binds `select-enable-clipboard' to `meow-use-clipboard'
  ;; around `kill-ring-save', and this var defaults to nil.  Set it t so
  ;; yanks/copies also land on the system clipboard (kill-ring stays in
  ;; sync with the pasteboard).
  (setq meow-use-clipboard t)
  ;; When an editing command (kill/change/pop-selection/...) is invoked
  ;; with no active selection, fall back to the char/word/grab-level
  ;; variant instead of erroring.  This is what makes `r' delete a
  ;; single character and `s' change a single character when nothing is
  ;; selected — central to the issue #506 layout.
  (setq meow-selection-command-fallback
        '((meow-change          . meow-change-char)
          (meow-kill            . meow-delete)
          (meow-cancel-selection . keyboard-quit)
          (meow-pop-selection   . meow-pop-grab)
          (meow-beacon-change   . meow-beacon-change-char)))
  ;; Use SPC k (not SPC m) as the Meta prefix in keypad state.
  (setq meow-keypad-meta-prefix ?k)
  ;; Because `k' is the Meta prefix, `SPC k k' resolves to `M-k' and
  ;; `SPC k x' to `M-x'.  Swap the two so that the natural double-tap
  ;; `SPC k k' opens the command palette (execute-extended-command — all
  ;; functions, vertically completed via vertico), while
  ;; `SPC k x' kills a sentence.  execute-extended-command is still on
  ;; `:' in normal state (see meow-setup).
  (global-set-key (kbd "M-k") #'execute-extended-command)
  (global-set-key (kbd "M-x") #'kill-sentence)
  (meow-setup)
  (meow-global-mode 1)
  ;; Mouse selections in insert state.  meow's shims nil out
  ;; `delete-active-region' on purpose (so region commands can't fire while
  ;; typing starts, see meow-shims.el), which makes Backspace ignore a
  ;; mouse-dragged selection — it deletes just one char.  Restore the
  ;; variable (AFTER `meow-global-mode' enables the shims) and turn on
  ;; `delete-selection-mode' so a drag-selected region behaves GUI-style in
  ;; insert state: Backspace deletes it, typing replaces it.  Meow's own
  ;; commands carry no `delete-selection' property, so normal-state
  ;; selections are unaffected.  Cmd+X (s-x, bound below) also deletes the
  ;; selection in any state.
  (setq delete-active-region t)
  (delete-selection-mode 1)
  ;; Mode-line indicator: colored state tag at the far left of the mode-line.
  ;; Uses the tokyonight-moon palette for each meow state's background.
  (setq meow-replace-state-name-list
        '((normal . "[N]")
          (motion . "[M]")
          (keypad . "[K]")
          (insert . "[I]")
          (beacon . "[B]")))
  (dolist (spec '((meow-normal-indicator  . "#ffc777") ; yellow
                  (meow-insert-indicator  . "#c3e88d") ; green
                  (meow-motion-indicator  . "#82aaff") ; blue
                  (meow-keypad-indicator  . "#c099ff") ; magenta
                  (meow-beacon-indicator  . "#ff757f"))); red
    (set-face-attribute (car spec) nil
                        :background (cdr spec)
                        :foreground "#222436"
                        :weight 'bold))
  (meow-setup-indicator)
  ;; Show the expand-selection number hints in org buffers too. Meow
  ;; disables them in org/markdown by default because they misalign with
  ;; variable-width fonts; we use a fixed-width font so they render fine.
  (setq meow-expand-exclude-mode-list
        (delq 'org-mode meow-expand-exclude-mode-list))
  ;; Text-object types for the ergonomic layout.  `angle' is registered with
  ;; the `pair' matcher so `< ... >' behaves like the bracket pairs.  The
  ;; char-thing-table assigns a home-row key to each thing type used by
  ;; meow-beginning/end/inner/bounds-of-thing (see meow-tutor-ergo).
  (meow-thing-register 'angle
                       '(pair ("<") (">"))
                       '(pair ("<") (">")))
  (setq meow-char-thing-table
        '((?f . round)
          (?d . square)
          (?s . curly)
          (?a . angle)
          (?r . string)
          (?v . paragraph)
          (?c . line)
          (?x . buffer))))

(provide 'keybinds)
