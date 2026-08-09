;;; music.el --- EMMS music player (local library + m3u playlists) -*- lexical-binding: t; -*-
;;
;; Local-only music playback via EMMS, backed by mpv — the same player used
;; by vplay/abook/pod. The library is rsynced to ~/Music/music-library
;; (straight from mainframe's /path/to/media/music_library), so there is no
;; WebDAV/streaming/secrets layer here: EMMS browses the local tree and
;; reads tags with the pure-elisp `emms-info-native' reader (no external
;; tag tool needed for mp3/ogg/flac/opus; see the m4a note in `:config').
;;
;; Existing .m3u playlists are first-class:
;;   * read  — `emms-add-playlist' / `emms-play-playlist' (relative paths
;;             in the file resolve against the m3u's own directory);
;;   * write — `emms-source-playlist-save' on the current playlist buffer.
;;
;; EMMS modes are left in meow's default state (not forced into motion state
;; like abook/vplay/pod) so EMMS keeps its own keymap semantics; add motion-
;; state registration later if you want the ijkl descend/parent keys here.

(declare-function emms-browser "emms-browser")
(declare-function emms-browser-get-buffer "emms-browser")
(declare-function emms-browse-by "emms-browser")
(declare-function emms-info-initialize-track "emms-info")
(declare-function emms-info-track-description "emms-info")
(declare-function emms-track "emms")
(declare-function emms-source-file-directory-tree "emms-source-file")
(declare-function emms-source-file-directory-tree-internal "emms-source-file")
(declare-function emms-cache-sync "emms-cache")
(declare-function emms-cache-save "emms-cache")
(defvar emms-cache-db)            ; defined by emms-cache
(defvar emms-info-asynchronously) ; defcustom in emms-info
(defvar emms-info-functions)      ; defcustom in emms-info
(defvar emms-source-file-default-directory) ; defcustom in emms-source-file
(defvar emms-source-file-directory-tree-function) ; defcustom in emms-source-file
(defvar emms-browser-default-browse-type) ; defcustom in emms-browser

(defcustom me/music-library-directory
  (expand-file-name "~/Music/music-library")
  "Local mirror of the music library (rsynced from mainframe).
This is the tree EMMS indexes into its browseable cache."
  :type 'directory
  :group 'emms)

;;;###autoload
(defun me/music ()
  "Open the EMMS browser on the local music library.

On the first launch (empty cache) the tree under
`me/music-library-directory' is indexed into the EMMS cache. The
cache is persisted across sessions, so later launches are instant.
While indexing the browser shows EMMS' welcome screen — hit `b 1'
to refresh once it reports `all track information loaded'."
  (interactive)
  (unless (file-directory-p me/music-library-directory)
    (user-error "Music library not found: %s" me/music-library-directory))
  (require 'emms-browser)            ; loads emms + runs :config (we defer emms)
  (emms-browser)
  ;; Populate the cache once so the browser actually has tracks to show.
  ;; `emms-cache-enable' restores any previously persisted cache, so this
  ;; only runs the first time (or after the cache file is deleted).
  (when (and (boundp 'emms-cache-db)
             (zerop (hash-table-count emms-cache-db)))
    (message "Indexing music library %s …" me/music-library-directory)
    (me/music--index-library)))

(defun me/music--index-library ()
  "Scan `me/music-library-directory' into the EMMS cache.

Walks the tree and instantiates a track object per file with
`emms-track'; the cache is populated and tags read as a side
effect (via `emms-track-initialize-functions'). The play queue is
left untouched — unlike `emms-add-directory-tree', which would
dump the whole library into the current playlist and then force a
selection on it. The caller controls `emms-info-asynchronously'."
  (require 'emms-source-file)         ; `emms-source-file-directory-tree', regex
  (require 'emms)                     ; `emms-track'
  (let ((files (emms-source-file-directory-tree
                (expand-file-name me/music-library-directory)
                (emms-source-file-regex))))
    (mapc (lambda (file) (emms-track 'file file)) files)
    (length files)))

;;;###autoload
(defun me/music-reindex ()
  "Refresh the EMMS cache against the library on disc.

Drop tracks whose files are gone, force-re-read every cached
track's tags, and pick up newly added files, then persist the
cache and refresh any open browser.

Use this after rsyncing in new/changed music, or after first wiring
up `emms-info-initialize-track' on tracks cached before tags were
being read."
  (interactive)
  (unless (file-directory-p me/music-library-directory)
    (user-error "Music library not found: %s" me/music-library-directory))
  ;; These pull in emms and run its :config (emms itself is deferred by
  ;; `use-package-always-defer', so we must require on demand).
  (require 'emms-cache)
  (require 'emms-source-file)
  (require 'emms-browser)
  (message "Reindexing music library …")
  (let ((emms-info-asynchronously nil))    ; read inline so save is correct
    (emms-cache-sync 'force)               ; drop deleted + force re-read of cached
    (let ((n (me/music--index-library)))    ; pick up newly added files
      (emms-cache-save)
      (message "Reindex complete: %d files scanned, %d cached"
               n (hash-table-count emms-cache-db))))
  (when-let ((buf (emms-browser-get-buffer)))
    (with-current-buffer buf
      (emms-browse-by emms-browser-default-browse-type))))

(use-package emms
  :ensure t
  :config
  (require 'emms-player-mpv)
  (require 'emms-info-native)
  (require 'emms-source-file)
  (require 'emms-source-playlist)
  (require 'emms-browser)
  (require 'emms-playlist-mode)
  (require 'emms-cache)
  (emms-cache-enable)
  ;; Wire up tag reading. Without this `emms-track-initialize-functions'
  ;; stays nil and NO metadata is ever read — the browser then groups
  ;; everything under "unknown" (or shows nothing by artist/album).
  ;; (emms-standard/emms-devel add this for you; we configure by hand.)
  (add-to-list 'emms-track-initialize-functions #'emms-info-initialize-track)
  (setq emms-player-list '(emms-player-mpv)
        emms-info-functions '(emms-info-native)
        emms-source-file-default-directory me/music-library-directory
        ;; macOS ships BSD `find', whose -iregex uses a different dialect than
        ;; the Emacs-style regex EMMS builds — the default `find'-based walker
        ;; silently matches nothing. Use the pure-Elisp walker instead.
        emms-source-file-directory-tree-function #'emms-source-file-directory-tree-internal
        emms-track-description-function #'emms-info-track-description
        emms-browser-default-browse-type 'info-artist)
  ;; emms-info-native covers mp3 (id3) + ogg/flac/opus (vorbis comments) but
  ;; NOT m4a/mp4 tags. If m4a tracks show no metadata, install `exiftool' and
  ;; add `emms-info-exiftool' to `emms-info-functions' for universal coverage.
  )

(provide 'music)
;;; music.el ends here
