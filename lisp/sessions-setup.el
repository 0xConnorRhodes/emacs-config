;;; sessions-setup.el --- workspace sessions via tab-bar + tabspaces -*- lexical-binding: t; -*-
;;;
;;; Groups buffers into named "workspaces" you can toggle between.  Each
;;; workspace is a tab-bar tab (a complete frame window configuration)
;;; whose buffer-list is isolated by `tabspaces': `switch-to-buffer',
;;; `next-buffer', and `previous-buffer' only ever offer buffers that
;;; belong to the current workspace, and `ibuffer' shows one group
;;; HEADING per workspace (current first) via a dynamic
;;; `ibuffer-filter-groups' (see the ibuffer section below).
;;;
;;; The current workspace's name is shown in the global mode line
;;; (`me/workspace-mode-line-segment') so you always know where you are
;;; without the tab bar visible.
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
(declare-function tabspaces--current-tab-name "tabspaces")
(declare-function tabspaces--list-tabspaces  "tabspaces")
(declare-function tabspaces--buffer-list     "tabspaces")
(declare-function tabspaces-switch-buffer-and-tab "tabspaces")
(declare-function tab-bar--tab-index-by-name "tab-bar")
(declare-function tab-bar-switch-to-tab      "tab-bar")
(declare-function tab-bar--current-tab-find  "tab-bar")
(declare-function ibuffer-current-buffer     "ibuffer")
(declare-function ibuffer-visit-buffer       "ibuffer")
(declare-function enlight                 "enlight")
(defvar tabspaces-default-tab)
(defvar tabspaces-mode)
(defvar tabspaces-session)
(defvar tabspaces-session-auto-restore)
(defvar tab-bar-tabs-function)
(defvar ibuffer-filter-groups)
(defvar ibuffer-show-empty-filter-groups)
(defvar ibuffer-maybe-show-predicates)
(defvar me/notes-dir)                   ; org-setup.el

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
  ;; tabspaces' default `tabspaces-include-buffers' is '("*scratch*")',
  ;; which forces `*scratch*' into EVERY workspace's buffer list via
  ;; `tabspaces--local-buffer-p' — so it shows up in ibuffer and
  ;; `switch-to-buffer' in every tab even though the buffer itself is
  ;; shared.  We don't want a scratch buffer at all (the enlight
  ;; dashboard is the initial buffer, and it auto-kills on navigate-
  ;; away), so clear the list: nothing is force-included.
  (tabspaces-include-buffers nil)
  ;; Disable session persistence: tabspaces writes a `tabsession.el'
  ;; to `user-emacs-directory' on `kill-emacs-hook' (when
  ;; `tabspaces-session' is non-nil) and restores it on startup (when
  ;; `tabspaces-session-auto-restore' is non-nil).  We don't want
  ;; workspaces to survive a restart — each session starts fresh
  ;; from the enlight dashboard — so turn both off.  This also stops
  ;; the "Saved N non-project tab(s) to global session" message and
  ;; the leftover `~/.emacs.d/tabsession.el' file.
  (tabspaces-session nil)
  (tabspaces-session-auto-restore nil)
  :config
  (tabspaces-mode 1)
  ;; Rename the initial tab to tabspaces' default name so the
  ;; "remove-to-default" bookkeeping (which moves buffers you drop
  ;; from a workspace into a known home tab) has somewhere to put
  ;; them.  Without this the initial tab is named after whatever
  ;; buffer is current at startup.
  (tab-bar-rename-tab tabspaces-default-tab))

;;; --- workspace picker: default to previous tab -----------------------------
;; `tabspaces-switch-or-create-workspace' opens its completing-read
;; picker with the CURRENT tab pre-selected, so RET is a no-op.  We
;; want the opposite: bringing up the picker means you want to switch
;; away, so default to the MOST RECENTLY USED other tab.  That way
;; `SPC t s RET' toggles between your two most recent workspaces.
;;
;; "Previous" is determined from each tab's `time' alist entry (set
;; by `tab-bar-select-tab' on every switch): we take the non-current
;; tab with the highest timestamp.
(defun me/previous-workspace-name ()
  "Return the name of the most-recently-used tab that isn't current.
Returns nil when fewer than two tabs exist."
  (let* ((tabs (funcall tab-bar-tabs-function))
         (current (tab-bar--current-tab-find tabs))
         (others (delq current tabs)))
    (when others
      (let ((sorted (sort (copy-sequence others)
                          (lambda (a b)
                            (> (or (alist-get 'time a) 0)
                               (or (alist-get 'time b) 0))))))
        (alist-get 'name (car sorted))))))

(defun me/switch-or-create-workspace (&optional workspace)
  "Switch to workspace WORKSPACE, or create it if it doesn't exist.
Like `tabspaces-switch-or-create-workspace' but the completing-read
picker defaults to the most-recently-used OTHER tab, so `SPC t s RET'
toggles between your two most recent workspaces.  Typing a new name
still creates a fresh workspace."
  (interactive
   (let* ((tabs (tabspaces--list-tabspaces))
          (default-tab (me/previous-workspace-name)))
     (if (not tabs)
         (list (completing-read "Workspace name: " nil))
       (list (completing-read "Select or create tab: " tabs
                              nil nil nil nil default-tab)))))
  (if (and workspace (not (string-empty-p workspace))
           (member workspace (tabspaces--list-tabspaces)))
      (tab-bar-switch-to-tab workspace)
    (tab-new)
    (tab-rename workspace)))

;;; --- leader keybindings ----------------------------------------------------
;; Prefix `t' (i.e. `SPC t …' under meow's SPC leader) — mnemonic for
;; "tab/workspace".  Installed after meow-keymap loads (same pattern
;; as windows-setup.el).
;;
;;   t t  /  t s     picker — switch to or create a workspace by name
;;                   (defaults to the previous tab, so RET toggles)
;;   t o             open or create a project workspace
;;   t [  /  t ]     quick-cycle previous / next workspace
;;   t b             switch-to-buffer (workspace-scoped via the remap)
;;   t D             close workspace (buffers move to the default tab)
;;   t k             kill all workspace buffers and close the tab
;;   t w             flash workspace names in the echo area
;;   t r             rename current workspace
(with-eval-after-load 'meow-keymap
  (meow-leader-define-key
   '("t t" . me/switch-or-create-workspace)
   '("t s" . me/switch-or-create-workspace)
   '("t o" . tabspaces-open-or-create-project-and-workspace)
   '("t b" . tabspaces-switch-to-buffer)
   '("t [" . tab-previous)
   '("t ]" . tab-next)
   '("t D" . tabspaces-close-workspace)
   '("t k" . tabspaces-kill-buffers-close-workspace)
   '("t w" . tabspaces-show-workspaces)
   '("t r" . tab-bar-rename-tab)))

;;; --- mode-line: current workspace name -------------------------------------
;; The tab bar is hidden, so there is no visual indication of which
;; workspace you're in.  Add a segment to `global-mode-string' that
;; shows " [WorkspaceName]" in every mode line.  Evaluated per-buffer
;; but cheap (one cons + propertize), so it has no measurable cost.
(defvar me/workspace-mode-line-installed nil
  "Non-nil once the workspace segment has been added to `global-mode-string'.")

(defun me/workspace-mode-line-segment ()
  "Return a mode-line segment showing the current workspace name.
Renders \" [Name]\" when tabspaces is active, otherwise nil."
  (when (and (boundp 'tabspaces-mode) tabspaces-mode)
    (let ((name (tabspaces--current-tab-name)))
      (when name
        (propertize (concat " [" name "]")
                    'face 'mode-line-emphasis)))))

(unless me/workspace-mode-line-installed
  (add-to-list 'global-mode-string
               '(:eval (me/workspace-mode-line-segment))
               t)
  (setq me/workspace-mode-line-installed t))

;;; --- ibuffer: one group heading per workspace ------------------------------
;; ibuffer ignores the frame `buffer-predicate' that scopes buffer
;; switching, so it needs its own wiring.  Instead of hiding other
;; workspaces' buffers (the previous `me/ibuffer-filter-to-workspace'
;; predicate filter), every workspace gets its own ibuffer FILTER GROUP
;; heading — the built-in grouping mechanism (`ibuffer-filter-groups',
;; the `/ g' keybindings in ibuffer).  Buffers in no workspace fall
;; through to a trailing "Other" catch-all group; background-warmed
;; agenda buffers are hidden outright (`C-u g' reveals them).
;;
;; Groups are rebuilt before every `ibuffer-update' (advice below), so
;; the initial open, `g' refreshes, and the focus refresh in
;; ibuffer-setup.el all stay current.  Group predicates are evaluated
;; by ibuffer with the candidate buffer current (`ibuffer-filter-by-
;; predicate' semantics), and membership is recomputed from live tab
;; state each time, so a buffer stays under its workspace's heading
;; from the moment it's opened there.
(defun me/workspace-buffers (name)
  "Return the live buffers belonging to workspace NAME.
Current tab: the frame's `buffer-list'.  Other tabs: the `wc-bl'
entry tab-bar stores in the tab's window configuration when you
switch away.  Same source `tabspaces--local-buffer-p' uses, so
ibuffer groups always match what `switch-to-buffer' offers."
  (when-let* ((idx (tab-bar--tab-index-by-name name)))
    (tabspaces--buffer-list nil idx)))

(defconst me/ibuffer-other-group "Other"
  "Name of the trailing group for buffers in no workspace.
Replaces ibuffer's built-in \"Default\" catch-all, whose name
collides with the tabspaces \"Default\" workspace heading.")

(defvar me/ibuffer--workspace-buffers nil
  "Every buffer in some workspace, snapshotted before each `ibuffer-update'.
Lets `me/ibuffer-background-agenda-buffer-p' test membership with one
`memq' instead of rebuilding every workspace's list per buffer.")

(defun me/ibuffer-background-agenda-buffer-p (buf)
  "Non-nil if BUF visits a notes-vault .org file and is in no workspace.
These are the buffers the agenda pre-warm (org-setup.el) opens in the
background — hundreds of them.  Listed in `ibuffer-maybe-show-predicates',
so ibuffer hides them unless refreshed with a prefix arg (`C-u g').
A vault file you open yourself joins a workspace and stays visible."
  (when-let* ((file (buffer-file-name buf)))
    (and (string-suffix-p ".org" file)
         (string-prefix-p (file-name-as-directory me/notes-dir) file)
         (not (memq buf me/ibuffer--workspace-buffers)))))

(defun me/ibuffer-workspace-filter-groups ()
  "Return an `ibuffer-filter-groups' alist: one group per workspace.
Current workspace first (ibuffer assigns each buffer to the first
matching group), the rest in tab order, then the `Other' catch-all for
buffers in no workspace.  The predicate form is data evaluated by
ibuffer per candidate buffer, with that buffer current — see
`ibuffer-filter-by-predicate'."
  (let* ((current (tabspaces--current-tab-name))
         (others (delete current (tabspaces--list-tabspaces))))
    (append
     (mapcar (lambda (name)
               ;; Filter shape is (predicate . FORM) — a plain cons, matching
               ;; what `ibuffer-filter-by-predicate' installs.  The dispatch
               ;; (`ibuffer-included-in-filter-p-1') hands (cdr filter) to the
               ;; predicate's eval, so wrapping FORM in a list breaks it.
               (list name
                     (cons 'predicate
                           `(memq (current-buffer)
                                  (me/workspace-buffers ,name)))))
             (cons current others))
     ;; Catches everything left, so ibuffer's own "Default" is always
     ;; empty (and hidden — see `me/ibuffer-group-by-workspace').
     (list (list me/ibuffer-other-group '(predicate . t))))))

(defun me/ibuffer-group-by-workspace ()
  "Point `ibuffer-filter-groups' at one group per workspace."
  ;; `ibuffer-update' silently ignores `ibuffer-filter-groups' unless
  ;; ibuf-ext is loaded (it then dumps everything under one "Default"
  ;; group), so make sure it is.
  (require 'ibuf-ext)
  ;; Hide the always-empty built-in "Default" group.  Workspace groups are
  ;; never empty (a tab always displays at least one buffer).
  (setq ibuffer-show-empty-filter-groups nil)
  (add-to-list 'ibuffer-maybe-show-predicates
               #'me/ibuffer-background-agenda-buffer-p)
  (setq me/ibuffer--workspace-buffers
        (mapcan (lambda (ws) (copy-sequence (me/workspace-buffers ws)))
                (tabspaces--list-tabspaces)))
  (setq ibuffer-filter-groups (me/ibuffer-workspace-filter-groups)))

(define-advice ibuffer-update (:before (&rest _) me-group-by-workspace)
  "Regroup the ibuffer listing by workspace before every update.
Advice rather than `ibuffer-hook' because the hook only runs on the
`ibuffer' command itself; this also covers `g' and the focus refresh
in ibuffer-setup.el, so headings never go stale.  Side effect: manual
filter groups (`/ g', `/ R') are overwritten on the next refresh."
  (me/ibuffer-group-by-workspace))

(defun me/workspace-of-buffer (buffer-name)
  "Return the first workspace whose buffer list contains BUFFER-NAME, or nil."
  (catch 'found
    (dolist (ws (tabspaces--list-tabspaces))
      (when (member buffer-name
                    (mapcar #'buffer-name (me/workspace-buffers ws)))
        (throw 'found ws)))))

(defun me/ibuffer-visit ()
  "Visit the entry at point, keeping buffers in their workspace.
On a group heading line: switch to that workspace — its window
splits and buffers are restored as they were left.  On a buffer
line: switch to that buffer's workspace and select it there, so a
buffer never leaks into the current workspace.  Buffers in no
workspace (the trailing \"Other\" catch-all group) are visited in
the current workspace like `ibuffer-visit-buffer'."
  (interactive)
  (if-let* ((group (get-text-property (point) 'ibuffer-filter-group-name)))
      (cond ((member group (tabspaces--list-tabspaces))
             (tab-bar-switch-to-tab group))
            (t (message "%s is not a workspace" group)))
    (let* ((buf (ibuffer-current-buffer t))
           (name (buffer-name buf)))
      (if (me/workspace-of-buffer name)
          (tabspaces-switch-buffer-and-tab name)
        (ibuffer-visit-buffer)))))

(provide 'sessions-setup)
