;;; custom-options.el --- values I tweak from time to time -*- lexical-binding: t; -*-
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
(customize-set-variable 'me-devsession-harness "claude")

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
 '(("pi"    . "zai/glm-5.2")
   ; cursor-grok-4.5-medium, composer 2.5... (have to ask about this one to research later but want it nonfast)
   ("agent" . "composer-2.5")
   ("claude" . "claude-opus-4-8")))

;; Whether devsessions may run Gradle / android-release on mainframe.
;; nil      -> land source with `devsession-land', build APKs elsewhere
;; t        -> build APKs on the server
(customize-set-variable 'me-devsession-android-builds nil)

;;; --- agent-messenger -----------------------------------------------------

;; Base URL of the agent-messenger service.  The public Caddy vhost works
;; from every host (traveller / mainframe / thinkpad).  This is set here —
;; not just as the `defcustom' default in agent-messenger.el — because a
;; defcustom default does NOT overwrite an already-bound variable on
;; `me/reload-config', whereas this file is re-evaluated top-to-bottom every
;; load, so `customize-set-variable' re-applies it.  Net effect: a plain
;; `git pull` + `me/reload-config' is enough to (re)establish the value, with
;; no restart and no manual `setq'.
(customize-set-variable 'me-agent-messenger-base-url
                        "https://agents.example.com")

(provide 'custom-options)
;;; custom-options.el ends here
