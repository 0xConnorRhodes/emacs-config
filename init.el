;;; init.el --- entry point
;;;
;;; Bootstraps elpaca + use-package, sets core editor UI/file defaults,
;;; then loads feature modules from lisp/ (org-setup, meow-setup).

;;; --- elpaca bootstrap ----------------------------------------------------
(defvar elpaca-installer-version 0.12)
(defvar elpaca-directory (expand-file-name "elpaca/" user-emacs-directory))
(defvar elpaca-builds-directory (expand-file-name "builds/" elpaca-directory))
(defvar elpaca-sources-directory (expand-file-name "sources/" elpaca-directory))
(defvar elpaca-order '(elpaca :repo "https://github.com/progfolio/elpaca.git"
                              :ref nil :depth 1 :inherit ignore
                              :files (:defaults "elpaca-test.el" (:exclude "extensions"))
                              :build (:not elpaca-activate)))
(let* ((repo  (expand-file-name "elpaca/" elpaca-sources-directory))
       (build (expand-file-name "elpaca/" elpaca-builds-directory))
       (order (cdr elpaca-order))
       (default-directory repo))
  (add-to-list 'load-path (if (file-exists-p build) build repo))
  (unless (file-exists-p repo)
    (make-directory repo t)
    (when (<= emacs-major-version 28) (require 'subr-x))
    (condition-case-unless-debug err
        (if-let* ((buffer (pop-to-buffer-same-window "*elpaca-bootstrap*"))
                  ((zerop (apply #'call-process `("git" nil ,buffer t "clone"
                                                  ,@(when-let* ((depth (plist-get order :depth)))
                                                      (list (format "--depth=%d" depth) "--no-single-branch"))
                                                  ,(plist-get order :repo) ,repo))))
                  ((zerop (call-process "git" nil buffer t "checkout"
                                        (or (plist-get order :ref) "--"))))
                  (emacs (concat invocation-directory invocation-name))
                  ((zerop (call-process emacs nil buffer nil "-Q" "-L" "." "--batch"
                                        "--eval" "(byte-recompile-directory \".\" 0 'force)")))
                  ((require 'elpaca))
                  ((elpaca-generate-autoloads "elpaca" repo)))
            (progn (message "%s" (buffer-string)) (kill-buffer buffer))
          (error "%s" (with-current-buffer buffer (buffer-string))))
      ((error) (warn "%s" err) (delete-directory repo 'recursive))))
  (unless (require 'elpaca-autoloads nil t)
    (require 'elpaca)
    (elpaca-generate-autoloads "elpaca" repo)
    (let ((load-source-file-function nil)) (load "./elpaca-autoloads"))))
(add-hook 'after-init-hook #'elpaca-process-queues)
(elpaca `(,@elpaca-order))

(elpaca elpaca-use-package
  (elpaca-use-package-mode))

(elpaca-wait)

(setq use-package-always-defer t
      use-package-always-ensure t
      use-package-expand-minimally t)

;;; --- core editor / UI defaults ------------------------------------------
;; `emacs' is a built-in feature: always already loaded, so :custom and
;; :config apply immediately. Mode activations are deferred to after-init
;; so they don't run during early startup.
(use-package emacs
  :ensure nil
  :custom
  (inhibit-startup-screen t)
  (indent-tabs-mode nil)             ; spaces, not tabs (sets the default value)
  :config
  (prefer-coding-system 'utf-8)
  (set-language-environment "UTF-8")
  :hook
  (after-init .
   (lambda ()
     (column-number-mode 1)
     (global-display-line-numbers-mode 1)
     (global-hl-line-mode 1)
     (show-paren-mode 1)
     (electric-pair-mode 1))))

;;; --- theme ---------------------------------------------------------------
;; tokyonight-themes (xuchengpeng) — overrides the modus-vivendi fallback
;; loaded in early-init.el. Not on MELPA, so install from GitHub directly.
;; :wait t blocks until the package is built so the theme loads on the
;; same run rather than after restart.
(use-package tokyonight-themes
  :ensure (:fetcher github :repo "xuchengpeng/tokyonight-themes" :wait t)
  :demand t
  :config
  (load-theme 'tokyonight-moon t))

;;; --- files ---------------------------------------------------------------
(use-package recentf
  :ensure nil
  :hook (after-init . recentf-mode)
  :custom (recentf-max-saved-items 60))

(use-package saveplace
  :ensure nil
  :hook (after-init . save-place-mode))

;;; --- frame font ----------------------------------------------------------
(add-to-list 'default-frame-alist '(font . "GeistMono Nerd Font 20"))

;;; --- modules -------------------------------------------------------------
(add-to-list 'load-path (expand-file-name "lisp/" user-emacs-directory))
(require 'org-setup)
(require 'meow-setup)
