;;; user-options.el --- values I tweak from time to time -*- lexical-binding: t; -*-
;;;
;;; Catch-all for personal knobs I flip between sessions — harness/model
;;; choices, etc.  These
;;; OVERRIDE the defcustom defaults defined in their feature modules, so
;;; this file MUST load after those modules do (init.el loads it last).
;;; Definitions + docstrings live with the feature; only the values live
;;; here.

;; Model for chat-with-file (SPC a f), the local pi side panel.  Same
;; provider/id form as above; nil lets pi pick its configured default.
;; chat-with-file only ever drives the pi harness, so no harness alist —
;; a single distinct default.
;; (customize-set-variable 'me-chat-with-file-model "provider/model-name") ; placeholder in the public edition

(provide 'user-options)
;;; user-options.el ends here
