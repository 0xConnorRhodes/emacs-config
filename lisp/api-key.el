;;; api-key.el --- shared reader for the api.example.com server key -*- lexical-binding: t; -*-
;;;
;;; Single source of truth for the api server key on disk:
;;; `~/.local/.secrets/api_server_key' — one file holding just the key
;;; (rendered by hosts/traveller/modules/local_secrets.py, mode 0600).
;;;
;;; Every emacs feature that calls the api (vplay's enriched /videos listing,
;;; org-present-cloud's /present/publish) reads it through `me/api-server-key'
;;; instead of each keeping its own copy in a per-feature .env bundle. On hosts
;;; without the file (e.g. mainframe), it falls back to $API_SERVER_KEY, which
;;; home-manager exports from sops.

(defgroup me/api-key nil
  "Shared api.example.com server key reader."
  :group 'tools)

(defcustom me/api-server-key-file
  (expand-file-name "~/.local/.secrets/api_server_key")
  "File holding the api.example.com server key (just the key, mode 0600).
Rendered by hosts/traveller/modules/local_secrets.py.
Used by every emacs feature that calls the api (vplay, org-present-cloud)."
  :type 'file
  :group 'me/api-key)

(defun me/api-server-key ()
  "Return the api.example.com server key (fresh read each call).
Reads `me/api-server-key-file'; falls back to $API_SERVER_KEY (mainframe
home-manager); signals `user-error' if neither is available. Not cached so
re-running traveller setup takes effect without restarting Emacs."
  (or (and (file-exists-p me/api-server-key-file)
           (string-trim
            (with-temp-buffer
              (insert-file-contents me/api-server-key-file)
              (buffer-string))))
      (getenv "API_SERVER_KEY")
      (user-error
       "No api key: render ~/.local/.secrets/api_server_key (traveller setup) or set $API_SERVER_KEY")))

(provide 'api-key)
;;; api-key.el ends here
