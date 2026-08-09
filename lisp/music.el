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

;;;###autoload
(defun me/music ()
  "Open the EMMS browser on the local music library."
  (interactive)
  (emms-browser))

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
  (setq emms-player-list '(emms-player-mpv)
        emms-info-functions '(emms-info-native)
        emms-source-file-default-directory
        (expand-file-name "~/Music/music-library")
        emms-browser-default-browse-type 'emms-browse-by-artist)
  ;; emms-info-native covers mp3 (id3) + ogg/flac/opus (vorbis comments) but
  ;; NOT m4a/mp4 tags. If m4a tracks show no metadata, install `exiftool' and
  ;; add `emms-info-exiftool' to `emms-info-functions' for universal coverage.
  )

(provide 'music)
;;; music.el ends here
