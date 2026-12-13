;;; completion-setup.el --- vertico + orderless minibuffer completion -*- lexical-binding: t; -*-
;;;
;;; Replaces built-in `fido-vertical-mode'.  fido forces a buffer-local
;;; `completion-styles' of (flex) in every minibuffer, so orderless can't
;;; take effect under it; vertico leaves `completion-styles' alone.
;;;
;;; Matching (fzf-like): input is split on spaces into components, every
;;; component must match, in any order, and each component matches
;;; fuzzily (`orderless-flex': its chars appear in order, gaps allowed).
;;; So "example person" and "examp" both find
;;; resources/people/example-person.org.
;;;
;;; Ranking: orderless filters but does not score, so
;;; `me/completion-sort' ranks literal hits first, then scores fuzzy-only
;;; hits fzf-style (word-start and consecutive-char bonuses, gap
;;; penalties).  Built-in `completion--flex-cost' was tried and ranked
;;; example-project.org above example-person.org for "examp".

(eval-when-compile (require 'cl-lib))
(declare-function vertico-sort-history-length-alpha "vertico")
(defvar orderless-component-separator)

;;; --- ranking ---------------------------------------------------------------
(defun me/completion--fuzzy-score (pat str)
  "fzf-style score of PAT matched as a subsequence of STR (higher = better).
Each matched char scores 16, plus 8 if it starts a word (string start or
after / - _ . space) and 4 if it directly follows the previous match;
gaps between matches cost 3 to open + 1 per extra char.  Computed with
an O(|PAT|*|STR|) affine-gap DP (Gotoh), case-insensitive.  Returns nil
when PAT is not a subsequence of STR."
  (let* ((pat (downcase pat)) (str (downcase str))
         (m (length pat)) (n (length str))
         (neg most-negative-fixnum)
         ;; prev-h[j]: best score with pattern[0..i-1] ending AT str[j].
         ;; prev-g[j]: best score with pattern[0..i-1] ending BEFORE j
         ;;            (gap penalty already charged up to j).
         (prev-h (make-vector n neg)) (prev-g (make-vector n neg))
         (h (make-vector n neg)) (g (make-vector n neg)))
    (dotimes (i m)
      (let ((pc (aref pat i)))
        (dotimes (j n)
          (let* ((bonus (if (or (= j 0) (memq (aref str (1- j)) '(?/ ?- ?_ ?. ?\s)))
                            8 0))
                 (from (cond ((= i 0) 0)
                             ((= j 0) neg)
                             (t (max (let ((p (aref prev-h (1- j))))
                                       (if (= p neg) neg (+ p 4)))
                                     (aref prev-g (1- j)))))))
            (aset h j (if (and (= (aref str j) pc) (/= from neg))
                          (+ from 16 bonus)
                        neg))
            (aset g j (if (= j 0) neg
                        (max (let ((p (aref h (1- j)))) (if (= p neg) neg (- p 3)))
                             (let ((p (aref g (1- j)))) (if (= p neg) neg (1- p))))))))
        (cl-rotatef prev-h h)
        (cl-rotatef prev-g g)))
    (let ((best (seq-max prev-h)))
      (unless (= best neg) best))))

(defun me/completion--rank (cand words)
  "Rank CAND against input WORDS: 0 best, 2 worst.
0 = every word is a literal substring and the candidate's basename starts
    with the first word; 1 = every word is a literal substring; 2 = fuzzy
    match only."
  (let ((case-fold-search t))
    (cond
     ((not (seq-every-p (lambda (w) (string-match-p (regexp-quote w) cand))
                        words))
      2)
     ((string-prefix-p (car words)
                       (file-name-nondirectory (directory-file-name cand))
                       t)
      0)
     (t 1))))

(defun me/completion-sort (cands)
  "Sort CANDS fzf-style for the current minibuffer input.
Ranks (see `me/completion--rank') come first; literal-hit ranks keep
vertico's default history -> length -> alpha order, so recent picks and
shorter paths lead.  Fuzzy-only hits are ordered by the summed
`me/completion--fuzzy-score' of the input words, best first.  With
empty input this is just vertico's default sort."
  (let* ((cands (vertico-sort-history-length-alpha cands))
         (input (minibuffer-contents-no-properties))
         ;; File prompts complete only the last path segment.
         (input (if minibuffer-completing-file-name
                    (file-name-nondirectory input)
                  input))
         ;; Split exactly as orderless does (the separator may be a
         ;; regexp string or a function).
         (words (seq-remove #'string-empty-p
                            (if (functionp orderless-component-separator)
                                (funcall orderless-component-separator input)
                              (split-string input orderless-component-separator t)))))
    (if (null words)
        cands
      (mapcar
       #'cdr
       ;; `sort' is stable, so ties keep vertico's default order.
       (sort (mapcar
              (lambda (c)
                (let ((rank (me/completion--rank c words)))
                  (cons (if (< rank 2) (list rank 0)
                          (list 2 (- (apply #'+ (mapcar
                                                 (lambda (w)
                                                   (or (me/completion--fuzzy-score w c) 0))
                                                 words)))))
                        c)))
              cands)
             (lambda (a b)
               (let ((ka (car a)) (kb (car b)))
                 (or (< (car ka) (car kb))
                     (and (= (car ka) (car kb)) (< (cadr ka) (cadr kb)))))))))))

;;; --- packages --------------------------------------------------------------
(use-package vertico
  :demand t
  :custom
  (vertico-cycle t)
  (vertico-sort-function #'me/completion-sort)
  :config
  (vertico-mode 1))

;; Path editing in file prompts, matching what fido did: RET on a
;; directory descends into it, DEL at a "/" deletes the whole segment.
(use-package vertico-directory
  :ensure nil                           ; ships inside the vertico package
  :after vertico
  :demand t
  :bind (:map vertico-map
              ("RET"   . vertico-directory-enter)
              ("DEL"   . vertico-directory-delete-char)
              ("M-DEL" . vertico-directory-delete-word))
  :hook (rfn-eshadow-update-overlay . vertico-directory-tidy))

(use-package orderless
  :demand t
  :custom
  (orderless-matching-styles '(orderless-literal orderless-regexp orderless-flex))
  (completion-styles '(orderless basic))
  (completion-category-defaults nil)
  ;; find-file: `basic' first so typed paths ("~/co<TAB>") still complete
  ;; by prefix, `partial-completion' for "/u/l/b" -> /usr/local/bin, then
  ;; orderless for fuzzy matching within a directory.
  (completion-category-overrides
   '((file (styles basic partial-completion orderless)))))

;; Persist minibuffer history so vertico's history sort ranks recent
;; picks first across restarts.
(use-package savehist
  :ensure nil
  :demand t
  :config
  (savehist-mode 1))

(provide 'completion-setup)
;;; completion-setup.el ends here
