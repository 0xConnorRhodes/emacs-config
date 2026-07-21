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
;; "pi" or "agent" (Cursor CLI).
(customize-set-variable 'me-devsession-harness "pi")

;; Harness -> default model alist.  Both adapters pass the value as
;; `--model'.
;;   pi    : provider/id form, e.g. "zai/glm-5.2"
;;   agent : Cursor slug from `agent models', e.g. "cursor-grok-4.5-medium"
;; A harness with no entry here picks its own default.
(customize-set-variable
 'me-devsession-models
 '(("pi"    . "zai/glm-5.2")
   ; cursor-grok-4.5-medium, composer 2.5... (have to ask about this one to research later but want it nonfast)
   ("agent" . "cursor-grok-4.5-medium")))

;; Whether devsessions may run Gradle / android-release on mainframe.
;; nil      -> land source with `devsession-land', build APKs elsewhere
;; t        -> build APKs on the server
(customize-set-variable 'me-devsession-android-builds nil)

(provide 'custom-options)
;;; custom-options.el ends here
