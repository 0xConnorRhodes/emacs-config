;;; markdown-setup.el --- Markdown / GFM editing -*- lexical-binding: t; -*-
;;;
;;; `markdown-mode' provides markup fontification (headings, bold,
;;; italic, lists, links, code spans).  `gfm-mode' is the GitHub-flavored
;;; variant, used here for README files so tables / task-list checkboxes /
;;; strikethrough light up.  `markdown-italic-underscore' swaps the
;;; delimiter roles so `_..._' is italic and `*...*' is bold (GFM
;;; convention, matching how GitHub renders).

(use-package markdown-mode
  :mode (("\\.\\(?:md\\|markdown\\)\\'" . markdown-mode)
         ("README\\.md\\'" . gfm-mode))
  :custom
  (markdown-italic-underscore t))

(provide 'markdown-setup)
;;; markdown-setup.el ends here
