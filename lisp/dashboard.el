;;; dashboard.el --- Enlight startpage (mirrors nvim snacks dashboard) -*- lexical-binding: t; -*-
;;;
;;; Uses the `enlight' package (MELPA) for a lightweight startpage buffer
;;; with an EMACS ASCII header and a single-key menu.  Mirrors the behaviour
;;; of the snacks dashboard in the nvim config:
;;;
;;;   1. Opens on startup via `initial-buffer-choice'.
;;;   2. Opens in any new split that holds a blank or duplicate buffer
;;;      — advice on `split-window', deferred via a zero-second timer,
;;;      same pattern as nvim's `WinNew' + `vim.schedule' autocmd.
;;;
;;; Single-key shortcuts (t/f/r/d/c/n) are bound in `enlight-mode-map'
;;; by `enlight-menu'.  Meow is set to MOTION state for the buffer:
;;; motion state has no `suppress-keymap', so keys not bound in the
;;; motion keymap (t, f, r, ...) fall through to the local map where
;;; the shortcuts live.  i/k move the cursor between items (bound
;;; globally in motion state); SPC gives the meow leader.

;; Packages not on `load-path' during batch compilation.
(declare-function me/eshell   "terminal")
(declare-function enlight      "enlight")
(declare-function enlight-menu "enlight-menu")
(declare-function recentf-open-files "recentf")
(defvar meow-mode-state-list)
(defvar enlight-content)

;;; --- ASCII header ---------------------------------------------------------
;; "EMACS" in the `cyberlarge' figlet font (was the neovim header — see
;; learnings — swapped to an editor-specific banner).
(defconst me/dashboard-header
  (concat
   " _______ _______ _______ _______ _______\n"
   " |______ |  |  | |_____| |       |______\n"
   " |______ |  |  | |     | |_____  ______|"))

;;; --- custom commands ------------------------------------------------------
(defun me/dashboard-new-buffer ()
  "Create and switch to a fresh empty buffer."
  (interactive)
  (switch-to-buffer (generate-new-buffer "untitled")))

;;; --- enlight configuration ------------------------------------------------
(use-package enlight
  :ensure t                               ; on MELPA
  :demand t                               ; load at startup for initial-buffer-choice
  :config
  (require 'enlight-menu)

  ;; Build content: ASCII header + single-key menu.  `enlight-menu'
  ;; binds each shortcut (e.g. "t") in `enlight-mode-map' via `keymap-set'
  ;; so pressing the key anywhere in the dashboard buffer runs the action.
  (setopt enlight-content
          (concat me/dashboard-header "\n\n"
                  (enlight-menu
                   '(("Quick Actions"
                      ("Terminal (eshell)"   me/eshell                 "t")
                      ("Find File"           find-file                 "f")
                      ("Recent Files"        recentf-open-files        "r")
                      ("New Buffer"          me/dashboard-new-buffer   "n")
                      ("Dired (home)"        (dired "~")               "d")
                      ("Open Config"         (find-file user-init-file) "c"))))))

  ;; Show the dashboard on startup instead of *scratch*.
  (setopt initial-buffer-choice #'enlight)

  ;; Meow motion state — same pattern as dired / proced.  Motion state's
  ;; keymap has no `suppress-keymap', so unbound keys (t, f, r, ...) fall
  ;; through to `enlight-mode-map'.  i/k move the cursor (global motion
  ;; binds); SPC gives the leader.  See learnings/
  ;; meow-state-keymaps-swallow-unbound-keys.md — that note applies to
  ;; NORMAL state only; insert and motion do not suppress.
  (with-eval-after-load 'meow
    (add-to-list 'meow-mode-state-list '(enlight-mode . motion))))

;;; --- show dashboard in new splits -----------------------------------------
;; Mirrors nvim's DashboardOnSplit autocmd (WinNew + vim.schedule).
;; `:around' advice on `split-window' captures the NEW window (the original's
;; return value); a zero-second timer defers the check so callers that
;; immediately set the buffer (e.g. `find-file-other-window') have already
;; done so by the time we look.  NB: `:after' advice receives the original's
;; ARGUMENTS, not its return value — the first arg to `split-window' is the
;; window to split (usually nil), so `:after' would never see the new window
;; and the guard `(windowp new-win)' was always nil.
(defun me/dashboard-on-split (orig-fn &rest args)
  "Show the enlight dashboard in the window ORIG-FN returns, if it is blank.
Calls ORIG-FN (`split-window') with ARGS and, when the new window ends up
holding a blank or duplicate buffer, swaps in the dashboard.  Returns the
new window so callers (e.g. `me/split-right') still receive it."
  (let ((new-win (apply orig-fn args)))
    (when (windowp new-win)
      (run-with-timer
       0 nil
       (lambda ()
         (when (window-live-p new-win)
           (let ((buf (window-buffer new-win)))
             (when (and
                    ;; buffer shown in more than one window (bare :split),
                    ;; or truly empty with no file (:new equivalent)
                    (or (> (length (get-buffer-window-list buf nil t)) 1)
                        (with-current-buffer buf
                          (and (not buffer-file-name)
                               (not (buffer-modified-p))
                               (<= (buffer-size) 0))))
                    ;; don't re-open an existing dashboard
                    (not (eq (buffer-local-value 'major-mode buf)
                             'enlight-mode)))
               (set-window-buffer new-win (enlight))))))))
    new-win))

(advice-add 'split-window :around #'me/dashboard-on-split)

(provide 'dashboard)
