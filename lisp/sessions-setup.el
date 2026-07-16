;;; sessions-setup.el --- workspace sessions via tab-bar + tabspaces -*- lexical-binding: t; -*-
;;;
;;; Groups buffers into named "workspaces" you can toggle between.  Each
;;; workspace is a tab-bar tab (a complete frame window configuration)
;;; whose buffer-list is isolated by `tabspaces': `switch-to-buffer',
;;; `next-buffer', and `previous-buffer' only ever offer buffers that
;;; belong to the current workspace.
;;;
;;; The visible tab bar is suppressed (`tab-bar-show' nil); switching is
;;; driven by a `completing-read' picker (`tabspaces-switch-or-create-
;;; workspace') and quick-cycle keys, both bound under the `TAB' leader
;;; prefix below.  The built-in primitive is `tab-bar-mode' (Emacs 27+);
;;; tabspaces is a thin layer that adds the per-tab buffer-predicate.

;; Tell the byte/native compiler about runtime-loaded functions and
;; variables without requiring them at compile time.  tabspaces is
;; installed by package.el into a directory not on `load-path' during
;; batch compilation; meow's helpers similarly load at runtime via the
;; use-package form in keybinds.el.
(declare-function meow-leader-define-key "meow-helpers")
(declare-function tabspaces-mode          "tabspaces")
(declare-function enlight                 "enlight")
(defvar tabspaces-default-tab)

;;; --- built-in tab-bar: invisible data layer --------------------------------
;; `tab-bar-mode' maintains the tab list (each tab is a full frame window
;; configuration), but `tab-bar-show' nil keeps the bar itself out of the
;; UI.  Tabs persist as frame data whether or not the bar is drawn — every
;; tab command works without it.  This is the foundation that tabspaces
;; and the leader-key picker below are built on.
(use-package tab-bar
  :ensure nil
  :demand t
  :custom
  ;; Never auto-show the bar.  Tabs are pure data; visibility is
  ;; independent of existence.  (Set `tab-bar-show' to `t' interactively
  ;; if you ever want to flash the bar and see where you are.)
  (tab-bar-show nil)
  ;; New tabs open to the enlight dashboard — same surface you see at
  ;; startup.  The dashboard auto-kills itself once you navigate to a
  ;; buffer in the tab (see `me/kill-dashboard-when-hidden' in
  ;; enlight-config.el), so it doesn't linger in the workspace's
  ;; buffer list.  Opening to the dashboard rather than inheriting the
  ;; current buffer also preserves the per-tab buffer isolation
  ;; tabspaces enforces: the prior tab's buffers don't leak into the
  ;; new workspace.
  ;;
  ;; Note: `me/kill-dashboard-when-hidden' defers its kill to the next
  ;; idle tick.  Without that deferral, the synchronous
  ;; `buffer-list-update-hook' fired inside this very lambda by
  ;; `enlight's `get-buffer-create' would kill the freshly-created
  ;; dashboard before `tab-bar-new-tab-to' could switch to it, raising
  ;; \"Selecting deleted buffer\".  See the function's docstring for
  ;; the full rationale.
  (tab-bar-new-tab-choice
   (lambda ()
     "Show the enlight dashboard.
Killed automatically once you navigate to another buffer in the
tab (see `me/kill-dashboard-when-hidden'), keeping the workspace's
buffer list lean."
     (enlight)))
  :config
  (tab-bar-mode 1))

;;; --- tabspaces: per-tab buffer isolation -----------------------------------
;; tabspaces (built-in deps only: tab-bar + project) installs a
;; frame-local `buffer-predicate' that hides buffers not in the current
;; tab's `buffer-list'.  The upshot: `switch-to-buffer', `next-buffer',
;; and `previous-buffer' only see this workspace's buffers — exactly the
;; "when I'm in group 1, I only see buffers in group 1" requirement.
;; It also remaps `switch-to-buffer' so the existing `b b' leader
;; binding (and Cmd+u / Cmd+o buffer cycling) inherit the scoping
;; automatically.
(use-package tabspaces
  :ensure t
  :demand t
  :custom
  ;; Remap `switch-to-buffer' to `tabspaces-switch-to-buffer', the
  ;; workspace-scoped variant.  The existing `b b' leader binding (and
  ;; every other switch-to-buffer invocation) is filtered automatically
  ;; — no separate command needed.
  (tabspaces-use-filtered-buffers-as-default t)
  ;; Disable tabspaces' own `C-c TAB' prefix; everything is driven
  ;; through meow leader keys (bound below) and a second route would
  ;; just fragment muscle memory.
  (tabspaces-keymap-prefix nil)
  :config
  (tabspaces-mode 1)
  ;; Rename the initial tab to tabspaces' default name so the
  ;; "remove-to-default" bookkeeping (which moves buffers you drop
  ;; from a workspace into a known home tab) has somewhere to put
  ;; them.  Without this the initial tab is named after whatever
  ;; buffer is current at startup.
  (tab-bar-rename-tab tabspaces-default-tab))

;;; --- leader keybindings ----------------------------------------------------
;; Prefix `t' (i.e. `SPC t …' under meow's SPC leader) — mnemonic for
;; "tab/workspace".  Installed after meow-keymap loads (same pattern
;; as windows-setup.el).
;;
;;   t t  /  t s     picker — switch to or create a workspace by name
;;   t o             open or create a project workspace
;;   t [  /  t ]     quick-cycle previous / next workspace
;;   t b             switch-to-buffer (workspace-scoped via the remap)
;;   t d             close workspace (buffers move to the default tab)
;;   t k             kill all workspace buffers and close the tab
;;   t r             remove current buffer from this workspace
;;   t w             flash workspace names in the echo area
;;   t R             rename current workspace
(with-eval-after-load 'meow-keymap
  (meow-leader-define-key
   '("t t" . tabspaces-switch-or-create-workspace)
   '("t s" . tabspaces-switch-or-create-workspace)
   '("t o" . tabspaces-open-or-create-project-and-workspace)
   '("t b" . tabspaces-switch-to-buffer)
   '("t [" . tab-previous)
   '("t ]" . tab-next)
   '("t d" . tabspaces-close-workspace)
   '("t k" . tabspaces-kill-buffers-close-workspace)
   '("t r" . tabspaces-remove-current-buffer)
   '("t w" . tabspaces-show-workspaces)
   '("t R" . tab-bar-rename-tab)))

(provide 'sessions-setup)
