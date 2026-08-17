;;; meow-tutor-ergo.el --- Meow tutor for the ergonomic (ijkl) layout -*- lexical-binding: t; -*-

;; The stock `meow-tutor' (in the meow package) hardcodes the qwerty
;; THING-cipher letters (r/s/c/g/p/l/d/b) and references commands the
;; ergonomic layout no longer binds (meow-undo, meow-backward-delete).
;; This module supplies a tutor body tailored to the layout defined in
;; keybinds.el and overrides `meow-tutor' so M-x meow-tutor shows it.
;;
;; Command keys are written as \\[cmd] placeholders: because Meow puts
;; its state keymaps in `emulation-mode-map-alists' and
;; `meow-normal-mode' is t by default, `substitute-command-keys'
;; resolves them against the live normal-state bindings (i/k/j/l, ...).

;;; Code:

(declare-function display-line-numbers-mode "simple")
(defvar meow-replace-state-name-list)

(defconst me/ergo-tutor-content
  "
             ███╗░░░███╗███████╗░█████╗░░██╗░░░░░░░██╗
             ████╗░████║██╔════╝██╔══██╗░██║░░██╗░░██║
             ██╔████╔██║█████╗░░██║░░██║░╚██╗████╗██╔╝
             ██║╚██╔╝██║██╔══╝░░██║░░██║░░████╔═████║░
             ██║░╚═╝░██║███████╗╚█████╔╝░░╚██╔╝░╚██╔╝░
             ╚═╝░░░░░╚═╝╚══════╝░╚════╝░░░░╚═╝░░░╚═╝░░

==================================================================
=             MEOW INTRODUCTION (ERGONOMIC LAYOUT)              =
==================================================================

 Meow is yet another modal editing mode for Emacs.  This tutor is
 adapted to the ergonomic (ijkl) layout defined in keybinds.el, where
 movement lives on an inverted-T and `n' / `;' are prefix keys.

 What's modal editing? How do I use Meow? Let's start our journey!

 If you wonder what a keystroke means when reading this, just ask
 Emacs! Press C-h k then press the key you want to query.

==================================================================
=                    BASIC CURSOR MOVEMENT                       =
==================================================================

  To move up, press \\[meow-prev-dwim]
  To move down, press \\[meow-next-dwim]
  To move left, press \\[meow-left]
  To move right, press \\[meow-right]
       ↑
       \\[meow-prev-dwim]
   ← \\[meow-left]   \\[meow-right] →
       \\[meow-next-dwim]
       ↓

 You can move the cursor using the \\[meow-left], \\[meow-next-dwim], \\[meow-prev-dwim], \\[meow-right] keys, as shown
 above. Arrow keys also work, but it is faster to use the \\[meow-left]\\[meow-next-dwim]\\[meow-prev-dwim]\\[meow-right]
 keys as they are closer to the other keys you will be using.
 Try moving around to get a feel for \\[meow-left]\\[meow-next-dwim]\\[meow-prev-dwim]\\[meow-right].
 Once you're ready, hold \\[meow-next-dwim] to continue to the next lesson.

 Meow provides modal editing which means you have different
 modes for inserting and editing text. The primary modes you will
 use are Normal mode and Insert mode. While in Normal mode, the
 keys you press won't actually type text. Instead, they will
 perform various actions with the text. This allows for more
 efficient editing. This tutor will teach you how you can make
 use of Meow's modal editing features. To begin, ensure your
 caps-lock key is not pressed and hold the \\[meow-next-dwim] key until you reach
 the first lesson.

================================================================
=                           DELETION                            =
================================================================

 Pressing the \\[meow-delete] key deletes the character under the cursor.
 (To delete backwards, enter Insert mode with \\[meow-insert] and use BACKSPACE,
 or move past the character first and press \\[meow-delete].)

 1. Move the cursor to the line below marked -->.
 2. Move the cursor to each extra character, and press \\[meow-delete] to
    delete it.

 --> Thhiss senttencee haass exxtra charracterss.
     This sentence has extra characters.

 Once both sentences are identical, move to the next lesson.

================================================================
=                          INSERT MODE                          =
================================================================

 Pressing the \\[meow-insert] key enters the Insert mode. In that mode you can
 enter text. <ESC> returns you back to Normal mode. The modeline
 will display your current mode. When you press \\[meow-insert], '%s'
 changes to '%s'.

 1. Move the cursor to the line below marked -->.
 2. Insert the missing characters with \\[meow-insert] key.
 3. Press <ESC> to return back to Normal mode.
 4. Repeat until the line matches the line below it.

 --> Th stce misg so.
     This sentence is missing some text.

 Note: If you want to move the cursor while in Insert mode, you
       can use the arrow keys instead of exiting and re-entering
       Insert mode.

================================================================
=                      MORE ON INSERT MODE                      =
================================================================

 Pressing \\[meow-insert] is not the only way to enter Insert Mode. Here are
 some other ways to enter Insert mode at different locations.

 Common examples of insertion commands include:

   \\[meow-insert]   - Insert cursor before the selection.
   \\[meow-append]   - Insert cursor after the selection.
   \\[meow-open-above]   - Insert new line above the current line.
   \\[meow-open-below]   - Insert new line below the current line.
   \\[meow-join] \\[meow-append] - Insert cursor at the start of the line.
   \\[meow-line] \\[meow-append] - Insert cursor at the end of the line.

 These commands are composable. \\[meow-join] will select the beginning of the
 current line up until the end of the non-empty line above.
 \\[meow-append] switches to Insert mode at the end of current selection.
 Using both commands together will result in the cursor position being at
 the beginning of the line (Insert mode). \\[meow-line] selects the whole
 line and enables the use of the same insertion commands.

 1. Move to anywhere in the line below marked -->.
 2. Press \\[meow-line] \\[meow-append], your cursor will move to the end of the line
    and you will be able to type.
 3. Type the necessary text to match the line below.
 4. Press \\[meow-join] \\[meow-append] for the cursor to move to the beginning of the line.
    This will place the cursor before -->. For now just return to
    Normal mode and move cursor past it.

 -->  sentence is miss
     This sentence is missing some text.

================================================================
=                             RECAP                             =
================================================================

 + Use the \\[meow-left], \\[meow-next-dwim], \\[meow-prev-dwim], \\[meow-right] keys to move the cursor.

 + Press \\[meow-delete] to delete the character under the cursor.

 + Press \\[meow-insert] to enter Insert mode to input text. Press <ESC> to
   return to Normal mode.

 + Press \\[meow-join] to select the start of the current line and
   the non-empty line above.

 + Press \\[meow-append] to enter Insert mode, with the cursor position being
   at the end of the selected region.

================================================================
=                    MOTIONS AND SELECTIONS                     =
================================================================

 Pressing \\[meow-next-word] will select everything from the cursor position
 until the end of the current word.
 Numbers that show up on the screen indicate a quick way to extend your selection.
 You can unselect the region with the \\[meow-cancel-selection] key.

 Pressing \\[meow-kill] will delete the current selection.

 The \\[meow-delete] key deletes the character below the cursor, while
 \\[meow-kill] deletes all of the selected text.

 1. Move the cursor to the line below marked -->.
 2. Move to the beginning of a word that needs to be deleted.
 3. Press \\[meow-next-word] to select a word.
 4. Press \\[meow-kill] to delete the selection.
 5. Repeat for all extra words in the line.

 --> This sentence pencil has vacuum extra words in the it.
     This sentence has vacuum words in it.

 Note: Pressing \\[meow-kill] without a selection will delete everything
       from cursor position until the end of line.

================================================================
=                       WORDS VS SYMBOLS                        =
================================================================

 Pressing \\[meow-word] will select the whole word under the cursor.
Pressing it again expands the selection to the whole symbol.  Symbols
are separated only by whitespace, whereas words can also be separated
by other characters (e.g. `-').  So on `hello-world', one press
selects `hello' and a second press extends to `hello-world'.

To understand the behavior better, do the following exercise:

 1. Move the cursor to the line below marked -->.
 2. Use \\[meow-word] once, then again, on each word in a sentence.
 3. Observe how the selection grows from word to symbol.

 --> Select-this and this.

================================================================
=                    EXTENDING SELECTION                        =
================================================================

 Motions are useful for extending the current selection and for
 quick movement around the text.

   \\[meow-next-word] - Moves forward to the end of the current word.
   \\[meow-back-word] - Moves backward to the beginning of the current word.
   \\[meow-next-symbol] - Moves to the end of the current symbol.
   \\[meow-back-symbol] - Moves to the start of the current symbol.

 After selecting the word under the cursor with \\[meow-word] you can
 extend the selection using the same commands.

   \\[meow-next-word] - Adds the next word to the selection.
   \\[meow-back-word] - Adds the previous word to the selection.
   \\[meow-next-symbol] - Adds the next symbol to the selection.
   \\[meow-back-symbol] - Adds the previous symbol to the selection.

 In-case too much gets selected, you can undo the previous selection
 with \\[meow-pop-selection] key.

 1. Move the cursor to the line below marked -->.
 2. Select the word with \\[meow-word].
 3. Extend the selection with \\[meow-next-word].
 4. Press \\[meow-kill] to delete the selection.

 --> This sentence is most definitelly not at all short.
     This sentence is short.

================================================================
=                        SELECTING LINES                        =
================================================================

 Pressing \\[meow-mark-line] selects the whole current line. From there,
 moving up/down with \\[meow-prev-dwim]/\\[meow-next-dwim] grows or
 shrinks the selection by whole lines — the line analogue of marking
 a word with \\[meow-word] and extending it by moving.

 Pressing \\[meow-line] also selects the whole line. Pressing it again will
 add the next line to the selection. Numbers can also be used
 to select multiple lines at once. After that, moving up/down with
 \\[meow-prev-dwim]/\\[meow-next-dwim] still grows or shrinks the
 selection by whole lines — the same sticky region as after
 \\[meow-mark-line]. Capital \\[meow-prev-expand-dwim]/\\[meow-next-expand-dwim]
 drop the selection and just move. Cursor position can be reversed with
 \\[meow-smart-reverse] to extend the selection in the other direction.

 1. Move the cursor to the second line below marked -->.
 2. Press \\[meow-line] to select the current line, and \\[meow-kill] to delete it.
 3. Move to the fourth line.
 4. Select 2 lines either by hitting \\[meow-line] twice or \\[meow-line] 1 in combination.
 5. Delete the selection with \\[meow-kill].
 6. (Optional) Try reversing the cursor and extending the selection.

 --> 1) Roses are red,
 --> 2) Mud is fun,
 --> 3) Violets are blue,
 --> 4) I have a car,
 --> 5) Clocks tell time,
 --> 6) Sugar is sweet,
 --> 7) And so are you.

================================================================
=                 EXTENDING SELECTION BY OBJECT                 =
================================================================

 Expanding the selected region is easy. In fact every motion
 command has its own expand type. Motions can be expanded in
 different directions and units.

 Common selection expanding motions by a THING:

   \\[meow-beginning-of-thing] - expand before cursor until beginning of...
   \\[meow-end-of-thing] - expand after cursor until end of...
   \\[meow-inner-of-thing] - select the inner part of...
   \\[meow-bounds-of-thing] - select the whole part of...

 Some of THING modifiers may include (ergonomic layout):

  f - round parenthesis
  d - square parenthesis
  s - curly parenthesis
  a - angle parenthesis
  r - string
  v - paragraph
  c - line
  x - buffer

 1. Move the cursor to the paragraph below.
 2. Type \\[meow-bounds-of-thing] v to select the whole paragraph.
 3. Type \\[meow-cancel-selection] to cancel the selection.
 4. Type \\[meow-inner-of-thing] c to select one line.
 5. Type \\[meow-cancel-selection] to cancel the selection.
 6. Play with the commands you learned this section. You can do anything
    you want with these powerful commands!

 War and Peace by Leo Tolstoy, is considered one of the greatest works of
 fiction.It is regarded, along with Anna Karenina (1873–1877), as Tolstoy's
 finest literary achievement. Epic in scale, War and Peace delineates in graphic
 detail events leading up to Napoleon's invasion of Russia, and the impact of the
 Napoleonic era on Tsarist society, as seen through the eyes of five Russian
 aristocratic families.Newsweek in 2009 ranked it top of its list of Top 100
 Books.Tolstoy himself, somewhat enigmatically, said of War and Peace that it was
 \"not a novel, even less is it a poem, and still less an historical chronicle.\"

================================================================
=                      MOVE AROUND THINGs                       =
================================================================

 You can also move around things. In fact, Meow combines move and
 selection together. Every time you select something, the cursor
 will move to the beginning/end/inner/bound of things depending
 on your commands. Let's practice!

 * How to jump to the beginning of buffer quickly?

   Type \\[meow-beginning-of-thing] and \"x\". Remember to come
   back by typing \\[meow-pop-selection].

 * How to jump to the end of buffer quickly?

   I believe you could figure it out. Do it!

 * How to jump to the end of the current brace block quickly?

   1. Move cursor to the function below marked -->.
   2. Type \\[meow-bounds-of-thing] and \"s\", then \\[meow-append].
  
   -->
   fn count_ones(mut n: i64) -> usize {
    let mut count: usize = 0;
    while 0 < n {
        count += (1 & n) as usize;
        n >>= 1;
    }
    count
   }

 Note: the `s' cipher selects a curly-brace PAIR. For language-aware
       whole-function selection, add `defun' to `meow-char-thing-table'
       (Meow needs the major mode for the programming language to find
       functions correctly). Then \\[meow-bounds-of-thing] d would select
       the whole function.

================================================================
=                   THE FIND/TILL COMMAND                       =
================================================================

 Type \\[meow-till] to select until the next specific character.
 \\[meow-find] is similar but jumps over that character.

 1. Move the cursor to the line below marked -->.
 2. Press \\[meow-till]. A prompt will appear in minibuffer.
 4. Type 'a'. The correct position for the next 'a' will be
    selected.

 --> I like to eat apples since my favorite fruit is apples.

 Note: If you want to go backwards, use \\[negative-argument] as a prefix.

================================================================
=                            RECAP                              =
================================================================

 + Unselect region with \\[meow-cancel-selection] key.

 + Reverse cursor position in selected region with \\[meow-smart-reverse] key.

 + Undo selection with \\[meow-pop-selection].

 + Press \\[meow-next-word] to select until the end of current word.

 + Press \\[meow-back-word] to select until the start of closest word.

 + Press \\[meow-next-symbol] to select until the end of symbol.

 + Press \\[meow-back-symbol] to select until the start of symbol.

 + Press \\[meow-line] to select the entire current line. Type \\[meow-line] again to
   select the next line.

 + Motion can be repeated multiple times by using a number modifier.

 + Extend selection by using THING modifiers
   Motion Prefix: (\\[meow-beginning-of-thing] \\[meow-end-of-thing] \\[meow-inner-of-thing] \\[meow-bounds-of-thing])
   THING as a Suffix: (f,d,s,a,r,v,c,x)

 + Find by a single character with \\[meow-till] and \\[meow-find].

================================================================
=                      THE CHANGE COMMAND                       =
================================================================

 Pressing \\[meow-change] will delete the current selection and switch to
 Insert mode. If there is no selection it will only delete
 the character under the cursor and switch to Insert mode.
 It is a shorthand for \\[meow-delete] \\[meow-insert].

 1. Move the cursor to the line below marked -->.
 2. Select the incorrect word with \\[meow-next-word].
 3. Press \\[meow-change] to delete the word and enter Insert mode.
 4. Replace it with correct word and return to Normal mode.
 5. Repeat until the line matches the line below it.

 --> This paper has heavy words behind it.
     This sentence has incorrect words in it.

================================================================
=                         KILL AND YANK                         =
================================================================

 The \\[meow-kill] key also copies the deleted content which can then be
 pasted with \\[meow-yank-dwim].

 1. Move the cursor to the line below marked -->.
 2. Type \\[meow-line] to select the line.
 3. Type \\[meow-kill] to cut the current selection.
 4. Type \\[meow-yank-dwim] to paste the copied content.
 5. You can paste as many times as you want.

 --> Violets are blue, and I love you.

================================================================
=                         SAVE AND YANK                         =
================================================================

 Pressing \\[meow-save] copies the selection, which can then be pasted
 with \\[meow-yank-dwim] under the cursor.

 1. Move the cursor to the line below marked -->.
 2. Press \\[meow-line] to select one line forward.
 3. Press \\[meow-save] to copy the current selection.
 4. Press \\[meow-yank-dwim] to paste the copied content.
 5. You can paste as many times as you want.

 --> Violets are blue, and I love you.

================================================================
=                            UNDOING                            =
================================================================

 Pressing \\[undo-only] triggers undo. The \\[undo-redo] key redoes the last
 undone change.

 1. Move the cursor to the line below marked -->.
 2. Move to the first error, and press \\[meow-delete] to delete it.
 3. Type \\[undo-only] to undo your deletion.
 4. Fix all the errors on the line.
 5. Type \\[undo-only] several times to undo your fixes.
 6. Type \\[undo-redo] to step forward through them again.

 --> Fiix the errors on thhis line and reeplace them witth undo.
     Fix the errors on this line and replace them with undo.

================================================================
=                             RECAP                             =
================================================================

 + Press \\[meow-change] to delete the selection and enter Insert mode.

 + Press \\[meow-save] to copy the selection.

 + Press \\[meow-yank-dwim] to paste the copied or deleted text.
   \\[meow-yank-pop-dwim] cycles through earlier kills.

 + Press \\[undo-only] to undo last change.

 + Press \\[undo-redo] to redo.

================================================================
=               BEACON (BATCHED KEYBOARD MACROS)                =
================================================================

 Keyboard macro is a function that is built-in to Emacs. Now with Meow, it's
 more powerful. We can do things like multi-editing with Beacon
 mode in Meow.

 Select a region, then press \\[meow-grab] to \"grab\" it, then enter
 Insert mode, meow will now enter Beacon mode. Meow will create multiple
 cursors and all edits you do to one cursor will be synced to other
 cursors after you exit Insert mode. Type \\[meow-pop-grab] to cancel
 grabbing.

 1. Move the cursor to the first line below marked -->.
 2. Select the six lines.
 3. Type \\[meow-grab] to grab the selection. Edits you
    make will be synced to the other cursors.
 4. Use Insert mode to correct the lines. Then exit Insert mode.
    Other cursors will fix the other lines after you exit Insert mode.
 5. Type \\[meow-pop-grab] to cancel the grabbing.

 --> Fix th six nes at same ime.
 --> Fix th six nes at same ime.
 --> Fix th six nes at same ime.
 --> Fix th six nes at same ime.
 --> Fix th six nes at same ime.
 --> Fix th six nes at same ime.
     Fix these six lines at the same time.

================================================================
=                     QUICK VISIT AND SEARCH                    =
================================================================

 The visit command \\[meow-visit] can help to select a symbol in your
 buffer with completion. Once you have something selected with the \\[meow-visit] key,
 you can use \\[meow-search] to search for the next occurrence of that selection.

 If you want a backward search, you can reverse the selection with \\[meow-smart-reverse]
 because \\[meow-search] will respect the direction of the current selection.

 1. Move the cursor to the line below marked -->.
 2. Select the word \"dog\" with \\[meow-visit] dog RET.
 3. Change it to \"cat\" with \\[meow-change] cat ESC.
 4. Save it with \\[meow-save].
 5. Search for next \"dog\" and replace it with \\[meow-search] then \\[meow-change].
 6. Repeat 5 to replace next \"dog\".

 --> I'm going to tell you something:
     dog is beautiful
     and dog is agile
     the last one, dog says meow

 Note: You can also start searching after \\[meow-word]. Actually, you
       can use \\[meow-search] whenever you have any kind of selection. The search command
       is built on regular expression. The symbol boundary will be
       added to your search if the selection is created with \\[meow-visit] or \\[meow-word].

================================================================
=               PREFIX KEYS: `n' AND `;'                        =
================================================================

 The ergonomic layout reserves two keys as in-Normal-mode prefixes:

   n  - editing commands
        nf . . . meow-comment
        nm . . . kmacro-edit-macro
        nn . . . downcase-dwim
        nN . . . capitalize-dwim

   ;  - general commands
        ;f . . . save-buffer
        ;F . . . save-some-buffers

 These live in the Normal keymap directly (not under SPC), so they
 are available without leaving the home row. Add more under either
 prefix as you see fit.

 Kmacro recording lives on the home row instead of under a prefix:

   m  . . . meow-kmacro (toggle recording)
   M  . . . kmacro-call-macro (run last macro)

================================================================
=                           KEYPAD                              =
================================================================

 One of the most notable features of Meow is the Keypad. It
 enables the use of modifier keybinds without pressing modifiers.

 To enter Keypad mode, press SPC in Normal mode or Motion mode.

 Once Keypad is started, your single key input, will be translated
 based on following rules:

 1. The first letter input, except x, c, h, k, g will be
  translated to C-c <key>.

  Example: a => C-c a

  Press SPC a, call the command on C-c a, which is
  undefined by default.

  2. k will be translated to M-, means next input should be
  modified with Meta.

  Example: k h => M-h

  Press SPC k h, call the command on M-h, which is
  mark-paragraph by default.

  3. Several keys are bound to prefixes similarly. Specifically,
  x -> C-x
  h -> C-h
  c -> C-c
  k -> M-
  g -> C-M-

 4. Any key following a prefix is interpreted as C-<key>.

 Example: x f => C-x C-f

 Press SPC x f, call the command on C-x C-f, which is
 find-file by default.

 5. Use SPC to indicate a literal key, which will not be modified with C-

  Example: k g SPC g => M-g g

  Press SPC k g SPC g, call the command on M-g g, which is
  goto-line by default.

 Sometimes, you can omit this SPC when there's no ambiguity.

 6. After one execution, regardless of success or failure, Keypad will
 quit automatically, and the previous mode will be enabled.

 7. To undo one input, press BACKSPACE. To cancel and exit Keypad
 immediately, press ESC or C-g.

================================================================
=                     MEOW CHEAT SHEET                          =
================================================================

 All these keybinds are shown on the cheat sheet which can be
 opened by pressing \\[meow-cheatsheet].

================================================================
=                  LAYOUT CHEAT SHEET (ERGO)                    =
================================================================

  Movement        Selection / thing     Editing
  ---------       ------------------    -------------------
  i  meow-prev    a  meow-word          d  meow-kill
  k  meow-next    A  meow-mark-line     D  meow-kill-line
                  s  meow-line
  j  meow-left    S  meow-goto-line     f  meow-change
  l  meow-right   w  meow-block         F  meow-change-line
  u  meow-back-word  q  meow-join      t  meow-delete
  o  meow-next-word  g  isearch-forward  T  meow-eldoc
  U  back-symbol  G  isearch-backward   c  meow-save
  O  next-symbol  p  meow-cancel-sel    C  meow-save-clipboard
  y  meow-search  P  meow-pop-selection v  meow-yank-dwim
  /  meow-visit   m  meow-kmacro        V  meow-yank-pop-dwim
  x  meow-till    M  kmacro-call-macro  e  meow-insert
  X  meow-find    N  upcase-dwim        r  meow-append
  z  query-replace nn downcase-dwim     E  meow-open-above
                 nN capitalize-dwim     R  meow-open-below
                 nm kmacro-edit-macro   h  undo-only
  IJKL = expand                          H  undo-redo
  variants of ijkl ,  beginning-of-thing b  open-line
  '  smart-reverse .  end-of-thing       B  split-line
                   <  inner-of-thing     [  indent-left
                   >  bounds-of-thing    ]  indent-right
  -  beginning-of-buffer  _  end-of-buffer
                   nf comment  ;f save-buffer
================================================================
")

(defun me/ergo-meow-tutor ()
  "Open a Meow tutor buffer for the ergonomic (ijkl) layout.
Replaces the stock `meow-tutor'.  Command references (\\[cmd]) are
resolved against the caller's live Meow keymaps, so the displayed
keys follow whatever is bound in keybinds.el."
  (interactive)
  (let* ((buf (get-buffer-create "*Meow Tutor*"))
         ;; Render in the current buffer: Meow's state keymaps live in
         ;; `emulation-mode-map-alists' and `meow-normal-mode' is t by
         ;; default, so `substitute-command-keys' resolves \\[cmd] to
         ;; the real normal-state keys (i/k/j/l, ...).
         (rendered (format (substitute-command-keys me/ergo-tutor-content)
                           (alist-get 'normal meow-replace-state-name-list)
                           (alist-get 'insert meow-replace-state-name-list))))
    (with-current-buffer buf
      (erase-buffer)
      (insert rendered)
      (goto-char (point-min))
      (display-line-numbers-mode))
    (switch-to-buffer buf)))

;;;###autoload
(with-eval-after-load 'meow-tutor
  (advice-add 'meow-tutor :override #'me/ergo-meow-tutor))

(provide 'meow-tutor-ergo)
;;; meow-tutor-ergo.el ends here
