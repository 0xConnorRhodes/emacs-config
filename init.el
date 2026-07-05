;;; init.el — minimal org-mode setup for notes (synced via notes-syncd)
;;;
;;; The notes-syncd daemon keeps ~/notes/*.org in sync with CouchDB in real
;;; time (bidirectional _changes longpoll + filesystem watch). For Emacs to
;;; coexist with it, two things matter:
;;;
;;;   1. global-auto-revert-mode — reloads buffers when the daemon writes a
;;;      remote change to disk (for buffers that are open but not dirty).
;;;   2. Lockfile detection — notes-syncd skips writing files whose `.#<name>`
;;;      Emacs lockfile exists (i.e. a buffer with unsaved changes), so an
;;;      active edit is never clobbered from underneath.
;;;
;;; No external packages. Pure built-in org-mode as shipped by emacs-plus.

;;; --- UI ------------------------------------------------------------------
(setq inhibit-startup-screen t)
(menu-bar-mode -1)
(when (fboundp 'tool-bar-mode) (tool-bar-mode -1))
(when (fboundp 'scroll-bar-mode) (scroll-bar-mode -1))

(setq-default indent-tabs-mode nil)            ; spaces, not tabs
(column-number-mode 1)
(global-display-line-numbers-mode 1)
(global-hl-line-mode 1)
(show-paren-mode 1)
(electric-pair-mode 1)

;;; --- files ---------------------------------------------------------------
(recentf-mode 1)
(save-place-mode 1)
(setq backup-by-copying t
      delete-old-versions t
      kept-new-versions 6
      kept-old-versions 2
      version-control t)

;;; --- auto-revert: this is what makes the daemon's writes appear ---------
(global-auto-revert-mode 1)
(setq auto-revert-verbose nil
      auto-revert-interval 1)                  ; re-check every second

;;; --- org-mode ------------------------------------------------------------
(setq org-directory (expand-file-name "~/notes"))
(setq org-agenda-files (list org-directory))
(setq org-default-notes-file (expand-file-name "inbox.org" org-directory))

(setq org-startup-indented t                   ; virtual indentation
      org-startup-folded 'show2levels          ; gentle initial folding
      org-pretty-entities t
      org-hide-leading-stars t
      org-adapt-indentation nil
      org-blank-before-new-entry '((heading . nil) (plain-list-item . nil))
      org-catch-invisible-edits 'show-and-error)

(add-hook 'org-mode-hook #'visual-line-mode)
(add-hook 'org-mode-hook #'(lambda () (setq line-spacing 0.15)))

;;; --- capture: mirrors the old nvim quick-note / meeting commands --------
(setq org-capture-templates
      `(("i" "inbox" entry
         (file ,(expand-file-name "inbox.org" org-directory))
         "* %?\n:PROPERTIES:\n:CREATED: %U\n:END:\n%i\n"
         :empty-lines 1)
        ("m" "meeting" entry
         (file+olp "mt.org" "Meetings")
         "* %^{Topic}\n:PROPERTIES:\n:CREATED: %U\n:END:\n%?\n"
         :empty-lines 1)
        ("d" "daily journal" entry
         (file+olp+datetree "journal.org")
         "* %^{Title}\n%U\n%?\n"
         :empty-lines 1)))
(global-set-key (kbd "C-c c") #'org-capture)
(global-set-key (kbd "C-c a") #'org-agenda)

;;; --- key bindings --------------------------------------------------------
(global-set-key (kbd "C-c l") #'org-store-link)
(global-set-key (kbd "C-x C-b") #'ibuffer)

;;; --- prefer utf-8 --------------------------------------------------------
(prefer-coding-system 'utf-8)
(set-language-environment "UTF-8")
