;;; user-options.el --- values I tweak from time to time -*- lexical-binding: t; -*-
;;;
;;; Catch-all for personal knobs I flip between sessions — harness/model
;;; choices for devsession dispatches, on-server build flags, etc.  These
;;; OVERRIDE the defcustom defaults defined in their feature modules, so
;;; this file MUST load after those modules do (init.el loads it last).
;;; Definitions + docstrings live with the feature; only the values live
;;; here.

;;; --- devsession ----------------------------------------------------------

;; Which harness a fresh devsession (SPC d e) runs under.
;; "pi", "agent" (Cursor CLI), or "claude" (Claude Code).
(customize-set-variable 'me-devsession-harness "pi")

;; Harness -> default model alist.  All three adapters pass the value as
;; `--model'.
;;   pi     : provider/id form, e.g. "zai/glm-5.2"
;;   agent  : Cursor slug from `agent models', e.g. "cursor-grok-4.5-medium"
;;   claude : Claude Code model id, e.g. "claude-opus-4-8" (Opus 4.8), or the
;;            "opus"/"sonnet" aliases; parameterized overrides work too
;;            (e.g. "claude-opus-4-8-thinking-high[fast=false]")
;; A harness with no entry here picks its own default.
(customize-set-variable
 'me-devsession-models
 '(("pi"    . "zai/glm-5.3-flash")
   ; cursor-grok-4.5-medium, composer 2.5... (have to ask about this one to research later but want it nonfast)
   ("agent" . "cursor-grok-4.6-high-fast")
   ("claude" . "claude-opus-4-8")))

;; Model picker menu for the per-dispatch override in the prompt buffer
;; (C-c C-m, or mouse-1 on the harness/model in the header line).
;; Two entry syntaxes, distinguished by the dot:
;;   ("model" . "harness")          — WITH a dot: no alias.  The string
;;     shown in the picker IS the model id sent to the harness as
;;     `--model', verbatim.
;;   ("alias" "model" "harness")    — WITHOUT a dot: an alias entry.
;;     The picker shows the friendly "alias" (e.g. "fable-5.1") but the
;;     harness receives the real "model" id (e.g. "claude-fable-5-1").
;; Picking an entry also switches the dispatch's harness to match.
;; Free-form input works too — the harness is inferred from the model's
;; shape ("provider/id" -> pi, "cursor-" -> agent, "claude"/aliases ->
;; claude).  This only feeds the override picker; a dispatch you don't
;; touch still uses `me-devsession-harness' + `me-devsession-models'.
(customize-set-variable
 'me-devsession-model-choices
 '(("zai/glm-5.3"               . "pi")
   ("zai/glm-5.3-flash"         . "pi")
   ("cursor-grok-4.6-high-fast" . "agent")
   ("cursor-grok-4.5-medium"    . "agent")
   ("fable"  . "claude")
   ("opus"   . "claude")
   ("sonnet" . "claude")))

;; Max devsessions the daemon runs at once.  Client-owned: Emacs upserts
;; this into the CouchDB `config' doc and devsessiond reads it live.  Flip
;; on the fly with `me/devsession-set-concurrency' (SPC d l).
(customize-set-variable 'me-devsession-max-concurrent 10)

;; Model for chat-with-file (SPC a f), the local pi side panel.  Same
;; provider/id form as above; nil lets pi pick its configured default.
;; chat-with-file only ever drives the pi harness, so no harness alist —
;; a single distinct default.
;; (customize-set-variable 'me-chat-with-file-model "provider/model-name") ; placeholder in the public edition

;; Whether devsessions may ship APKs via scripts/bin/android-release.
;; nil      -> no mainframe-local gradle for this session; APK changes
;;             still ship — android-release --force delegates to the
;;             thinkpad build server and deploys to the phone sync folder
;; t        -> android-release delegates the build to the thinkpad build
;;             server and deploys to the phone sync folder
(customize-set-variable 'me-devsession-android-builds t)

(provide 'user-options)
;;; user-options.el ends here
