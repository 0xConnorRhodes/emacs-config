;;; theme-setup.el --- per-theme overrides dispatcher -*- lexical-binding: t; -*-
;;;
;;; Auto-loads a personal override theme on top of whatever base theme is
;;; enabled, and auto-disables overrides that don't match. Lets you keep a
;;; collection of per-theme customizations (the rainbow org/markdown
;;; headings for tokyonight-moon, etc.) without forking any base theme.
;;;
;;; Convention: an override theme for base theme FOO lives at
;;;   lisp/themes/my-FOO-overrides-theme.el
;;; and is loaded automatically when FOO is loaded via `load-theme'.
;;; Shared helpers (color blending, rainbow spec generator) live in
;;; lisp/themes/my-themes-common.el.

;;; Code:

(require 'cl-lib)

(defconst my/overrides-dir
  (expand-file-name "themes" (file-name-directory (locate-library "theme-setup")))
  "Directory holding personal override themes and shared helpers.
Siblings of this file: themes/my-FOO-overrides-theme.el plus
themes/my-themes-common.el.")

;; Find override theme files by name (`load-theme') AND shared helpers
;; by feature (`require').
(add-to-list 'load-path my/overrides-dir)
(add-to-list 'custom-theme-load-path my/overrides-dir)

(defun my/--override-name-for (theme)
  "Return the override theme symbol for THEME, or nil if none exists.
Override is named `my-<THEME>-overrides' and must be discoverable via
`custom-available-themes'."
  (let ((override (intern (format "my-%s-overrides" theme))))
    (and (memq override (custom-available-themes))
         override)))

(defun my/--override-p (theme)
  "Return non-nil if THEME is one of our override themes."
  (let ((name (symbol-name theme)))
    (and (string-prefix-p "my-" name)
         (string-suffix-p "-overrides" name))))

(defun my/load-theme-with-overrides (orig-fn theme &optional no-confirm no-enable &rest _args)
  "Advice around `load-theme' that auto-enables matching override themes.
When the user loads a BASE theme, every currently-enabled theme (the
old base plus its override) is disabled first so the new theme FULLY
replaces the old — `load-theme' only adds to `custom-enabled-themes',
it never tears down the previously-active base, so without this the old
base's face specs keep merging into the new one (e.g. tokyonight org
heading colors bleeding into modus-operandi). Then a matching override
(`my-THEME-overrides') is loaded on top synchronously.

When the user loads an OVERRIDE theme (the recursive call below), only
other override themes are torn down.

The override load happens inside the base `load-theme' call — i.e. it
re-enters this advice recursively — but `my/--override-name-for'
returns nil for an override theme (its `my-my-FOO-overrides-overrides'
form does not exist), so there is no infinite recursion. Errors in the
override are caught so a broken override never breaks the base theme."
  (if (my/--override-p theme)
      ;; Loading an override theme (recursive call from the prog1 below):
      ;; disable any OTHER override currently enabled so only one
      ;; override stack is active at a time.
      (dolist (enabled custom-enabled-themes)
        (when (and (my/--override-p enabled)
                   (not (eq enabled theme)))
          (disable-theme enabled)))
    ;; Loading a base theme: it must fully REPLACE the current base.
    ;; Disable every enabled theme except the one being (re)loaded.
    (dolist (enabled custom-enabled-themes)
      (unless (eq enabled theme)
        (disable-theme enabled))))
  ;; Load the requested base theme.
  (prog1 (funcall orig-fn theme no-confirm no-enable)
    ;; Load matching override on top, synchronously, so faces are correct
    ;; before any buffer renders.  Previously this was deferred via
    ;; `run-at-time', which failed to apply the override reliably during
    ;; interactive startup (org headings kept the base theme's colors).
    (when-let* ((override (my/--override-name-for theme)))
      (condition-case err
          (load-theme override t)
        (error
         (message "theme-setup: override %s failed: %s" override err))))))

;; Emacs 31.1 made the stock `button' defface inherit `link', while this
;; base theme sets `link :inherit button'. When `load-theme' sets the link
;; face, the C face merger walks link→button; button is themed without an
;; explicit :inherit, so the unspecified attribute falls back to the
;; defface spec (:inherit link) and the merger signals "Face inheritance
;; results in inheritance cycle: button" — aborting init at GUI startup
;; (batch never realizes faces, so it loads clean).
;; A face-override-spec set here survives every `face-spec-recalc' (it is
;; applied after theme specs) and, being nil rather than unspecified,
;; stops the fallback into the defface spec. Runs before any `load-theme'
;; below, which is where the override theme can't help: the base theme
;; load itself is what errors.
(set-face-attribute 'button nil :inherit nil)

(advice-add 'load-theme :around #'my/load-theme-with-overrides)

(provide 'theme-setup)
;;; theme-setup.el ends here
