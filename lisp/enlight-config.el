;;; enlight-config.el --- Enlight startpage -*- lexical-binding: t; -*-
;;;
;;; Uses the `enlight' package (MELPA) for a lightweight startpage buffer
;;; with an EMACS ASCII header and a single-key menu.
;;;
;;;   1. Opens on startup via `initial-buffer-choice' (instead of *scratch*),
;;;      and also in each new tab via `tab-bar-new-tab-choice' (see
;;;      sessions-setup.el).
;;;   2. Auto-kills itself the moment it's no longer displayed in any
;;;      window — so once you open a file, switch buffers, or otherwise
;;;      navigate away, the dashboard disappears and never lingers in the
;;;      buffer list.
;;;
;;; Single-key shortcuts (d/f/r/n/h/c) are bound in `enlight-mode-map'
;;; by `enlight-menu'.  Launching any item kills the dashboard buffer so
;;; the target replaces it (no leftover *enlight* in the background).
;;; Meow is set to MOTION state for the buffer:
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
(defvar enlight-buffer-name)

;;; --- ASCII header ---------------------------------------------------------
;; "EMACS" in the `cyberlarge' figlet font (an editor-specific banner).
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

;;; --- startup / auto-kill state --------------------------------------------
;; The dashboard buffer created at startup, and a gate that delays
;; auto-killing until startup has finished (so churn during init — when the
;; dashboard is momentarily not yet seated in a window — can't kill it).
(defvar me/dashboard-buffer nil
  "The startup dashboard buffer; killed once it's no longer displayed.")

(defvar me/dashboard-ready nil
  "Non-nil once `emacs-startup-hook' has run and the dashboard may auto-kill.")

(defun me/initial-buffer-choice ()
  "Return the dashboard buffer, or the current buffer when files were passed.
When Emacs is launched with file arguments (e.g. `emacs -nw file.py'),
returns the current buffer (the file) so it fills the frame alone,
without a dashboard."
  (if (seq-some (lambda (a) (not (string-prefix-p "-" a)))
                (cdr command-line-args))
      (current-buffer)
    (setq me/dashboard-buffer (enlight))))

(defun me/kill-dashboard-when-hidden ()
  "Kill the *enlight* dashboard buffer once it's no longer visible.
Run from `buffer-list-update-hook': any action that replaces the
dashboard in its window (find-file, switch-to-buffer, a menu launch,
killing it) leaves it shown in no live window, at which point it is
killed so it doesn't linger in the buffer list.  Gated on
`me/dashboard-ready' so buffer-list churn during startup can't kill
it prematurely.

Matches by buffer name (`enlight-buffer-name', i.e. \"*enlight*\")
rather than a specific tracked buffer, so this covers both the
startup dashboard (`me/dashboard-buffer') and per-tab dashboards
opened via `tab-bar-new-tab-choice' in sessions-setup.el.  There is
only ever one `*enlight*' buffer (enlight reuses it via
`get-buffer-create'), so killing the name kills the right thing.

The kill is DEFERRED to the next idle tick via
`run-with-idle-timer'.  This is necessary because
`buffer-list-update-hook' fires synchronously during dashboard
creation: when `tab-bar-new-tab-choice' calls `(enlight)', the
package's internal `(get-buffer-create \"*enlight*\")' triggers
this hook while the buffer exists but has not yet been switched to
in any window — i.e. it is momentarily invisible.  Without
deferral, the hook would kill the freshly-created buffer
immediately, and `(enlight)' would then error with \"Selecting
deleted buffer\" while trying to `erase-buffer' on the now-dead
object.  Deferring to idle lets the surrounding synchronous
sequence (tab-bar's `switch-to-buffer' etc.) finish installing the
buffer in a window first; the deferred check then sees it visible
and leaves it alone."
  (when (and me/dashboard-ready
             (get-buffer enlight-buffer-name)
             (not (get-buffer-window (get-buffer enlight-buffer-name) t)))
    (run-with-idle-timer
     0 nil
     (lambda ()
       ;; Re-check inside the timer: by idle time the buffer may have
       ;; become visible (e.g. during a tab creation sequence) or may
       ;; have already been killed by a prior deferred run.
       (when (and (get-buffer enlight-buffer-name)
                  (not (get-buffer-window (get-buffer enlight-buffer-name) t)))
         (kill-buffer (get-buffer enlight-buffer-name))
         (setq me/dashboard-buffer nil))))))

(defun me/dashboard--launch (fn)
  "Run FN from the dashboard, then kill the originating dashboard buffer.
A symbol FN is called interactively (so it can prompt for input); any
other FN is called with no arguments.  The dashboard buffer that was
current when this runs is killed once FN finishes, so the launched
buffer replaces it rather than leaving it open in the background.  If FN
aborts (e.g. the user cancels `find-file' with C-g) the dashboard buffer
is left intact."
  (let ((dash-buf (current-buffer)))
    (if (symbolp fn)
        (call-interactively fn)
      (funcall fn))
    (when (buffer-live-p dash-buf)
      (kill-buffer dash-buf))))

;;; --- enlight configuration ------------------------------------------------
(use-package enlight
  :ensure t                               ; on MELPA
  :demand t                               ; load at startup for initial-buffer-choice
  :config
  (require 'enlight-menu)

  ;; Build content: ASCII header + single-key menu.  `enlight-menu'
  ;; binds each shortcut (e.g. "f") in `enlight-mode-map' via `keymap-set'
  ;; so pressing the key anywhere in the dashboard buffer runs the action.
  ;; Each action is wrapped in `me/dashboard--launch' so the launched
  ;; buffer REPLACES the dashboard buffer (killing it) instead of leaving
  ;; it open in the background.
  (setopt enlight-content
          (concat me/dashboard-header "\n\n"
                  (enlight-menu
                   '(("Quick Actions"
                      ("Terminal (eshell)"   (me/dashboard--launch 'me/eshell)                          "d")
                      ("Find File"           (me/dashboard--launch 'find-file)                          "f")
                      ("Recent Files"        (me/dashboard--launch 'recentf-open-files)                 "r")
                      ("New Buffer"          (me/dashboard--launch 'me/dashboard-new-buffer)            "n")
                      ("Dired (home)"        (me/dashboard--launch (lambda () (dired "~")))             "h")
                      ("Open Config"         (me/dashboard--launch (lambda () (find-file user-init-file))) "c"))))))

  ;; Show the dashboard on startup instead of *scratch*, but only when no
  ;; file arguments were given (see `me/initial-buffer-choice').
  (setopt initial-buffer-choice #'me/initial-buffer-choice)

  ;; Kill the dashboard the moment it's no longer displayed anywhere, so
  ;; it never lingers in the buffer list after you navigate away.  Covers
  ;; every path (menu launches, find-file, switch-to-buffer, killing it).
  (add-hook 'buffer-list-update-hook #'me/kill-dashboard-when-hidden)

  ;; Emacs creates *scratch* during startup regardless of
  ;; `initial-buffer-choice'; kill it on startup so it's never in the
  ;; buffer list either.  The same hook arms `me/dashboard-ready' so the
  ;; auto-kill logic only acts after startup churn has settled.
  (add-hook 'emacs-startup-hook
            (lambda ()
              (when (get-buffer "*scratch*")
                (kill-buffer "*scratch*"))
              (setq me/dashboard-ready t)))

  ;; Meow motion state — same pattern as dired / proced.  Motion state's
  ;; keymap has no `suppress-keymap', so unbound keys (t, f, r, ...) fall
  ;; through to `enlight-mode-map'.  i/k move the cursor (global motion
  ;; binds); SPC gives the leader.  See learnings/
  ;; meow-state-keymaps-swallow-unbound-keys.md — that note applies to
  ;; NORMAL state only; insert and motion do not suppress.
  (with-eval-after-load 'meow
    (add-to-list 'meow-mode-state-list '(enlight-mode . motion))))

(provide 'enlight-config)
