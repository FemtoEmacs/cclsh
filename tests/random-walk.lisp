;;;; -- Random walks over the line editor, completion, lexer and history --
;;;
;;; Deterministic simulation testing (24 December 2026), as Chezweb's
;;; tests/sim-editor.sh: one seed decides every key, every terminal size
;;; and every file of the walk's folder, and a failing walk is printed with
;;; its seed and shrunk to the shortest key sequence that still fails.
;;;
;;; Two walks share the keys: printable ASCII with the shell's own
;;; characters, Latin with combining accents, Greek, CJK, emoji with
;;; ZWJ and skin tones, flags, control keys, arrows, Alt keys, CSI-u keys
;;; and bracketed pastes.
;;;
;;;   core   Clinedi's incremental editor, fed the events READ-EVENT makes
;;;          of the bytes.  After every event: the cursor is in the text and
;;;          on a grapheme boundary; at a submit, the line is the text and
;;;          it goes to the history.  At a completion, COMPLETE-LINE's start
;;;          and candidates must make sense, and the completed text is
;;;          checked as typed text is.
;;;   loop   the whole interactive EDIT-LINE of CCLSH's line editor
;;;          (completion grid, suggestions, layout), with the terminal's
;;;          size changing at random.  Every text it highlights and
;;;          completes is checked; the line it returns holds no terminal
;;;          control.
;;;
;;;   quote  words of shell characters, escaped as completion inserts them
;;;          (COMPLETION--ESCAPE), must come back from COMMAND-LINE-WORDS
;;;          as the same words.
;;;
;;;   history  a history file with damaged lines between its entries: every
;;;          entry loads, in order (HISTORY-LOAD).
;;;
;;; The checks on a text: the lexer's tokens cover the line in order,
;;; from 0 to its end; HIGHLIGHT-LINE keeps the characters of the line
;;; (only colors are added); a history suggestion starts with the text.
;;;
;;;   sbcl --script tests/random-walk.lisp [SEED [WALKS [KEYS]]]

(load (merge-pathnames "../scripts/load-sbcl.lisp" *load-truename*))

(in-package #:cclsh)

(defvar *walk-state* 0)
(defvar *walk-size-seed* 0
  "The seed of the terminal sizes of a loop walk: the same for every try of
   a shrink, whatever keys it removes.")

(defun walk-random (n)
  "A number below N, from the walk's own generator (splitmix64)."
  (setf *walk-state* (ldb (byte 64 0) (+ *walk-state* #x9e3779b97f4a7c15)))
  (let ((z *walk-state*))
    (setf z (ldb (byte 64 0) (* (logxor z (ash z -30)) #xbf58476d1ce4e5b9)))
    (setf z (ldb (byte 64 0) (* (logxor z (ash z -27)) #x94d049bb133111eb)))
    (mod (logxor z (ash z -31)) n)))

(defun walk-pick (sequence) (elt sequence (walk-random (length sequence))))

(defparameter *walk-keys*
  (let ((esc (string (code-char 27))))
    (flet ((c (code) (string (code-char code))))
      (list
       ;; text
       "a" "z" "M" "0" " " " " "-" "." "/" "~" "*" "?" "$" "=" "\\" "\"" "'"
       "|" "&" ";" "<" ">" "(" ")" "#" "`" "{" "}" ","
       "é" (c #x301) "ñ" "α" "ω" "中" "文" "가" "🙂" "👍🏽"
       (concatenate 'string "👩" (c #x200d) "💻") "🇧🇷" "🇧" (c #x1f1f7)
       (c #x200b) (c #xfeff) (c 160)
       ;; words the walk's folder and completion know
       "ls " "cd " "make " "echo " "(car " "~/" "./" "*.txt" "$HOME"
       ;; control keys
       (c 1) (c 2) (c 4) (c 5) (c 6) (c 8) (c 9) (c 9) (c 11) (c 14) (c 16)
       (c 21) (c 23) (c 127) (c 3) (c 12) (c 13) (c 13) (c 10)
       ;; escapes: arrows, Alt, CSI-u, Shift-Tab, Home/End/Delete
       (concatenate 'string esc "[A") (concatenate 'string esc "[B")
       (concatenate 'string esc "[C") (concatenate 'string esc "[D")
       (concatenate 'string esc "b") (concatenate 'string esc "f")
       (concatenate 'string esc "d") (concatenate 'string esc (c 127))
       (concatenate 'string esc "[1;5C") (concatenate 'string esc "[1;5D")
       (concatenate 'string esc "[Z") (concatenate 'string esc "[H")
       (concatenate 'string esc "[F") (concatenate 'string esc "[3~")
       (concatenate 'string esc "[13;2u") (concatenate 'string esc "[127;5u")
       esc
       ;; bracketed pastes, one with a control character and an escape
       (concatenate 'string esc "[200~pasted text" esc "[201~")
       (concatenate 'string esc "[200~a" (c 7) "b" esc "[31mc" (c 13) "d" esc "[201~")
       (concatenate 'string esc "[200~é" (c #x301) "中🙂" esc "[201~")))))

(defun walk-keys (n)
  "N keys of the walk."
  (loop repeat n collect (walk-pick *walk-keys*)))

;;; The checks on a text

(define-condition walk-broken (error)
  ((what :initarg :what :reader walk-broken-what))
  (:report (lambda (c s) (write-string (walk-broken-what c) s))))

(defun walk-fail (control &rest arguments)
  (error 'walk-broken :what (apply #'format nil control arguments)))

(defun walk-strip-colors (text)
  "TEXT without its SGR color sequences."
  (with-output-to-string (out)
    (let ((i 0) (n (length text)))
      (loop while (< i n)
            do (let ((ch (char text i)))
                 (if (and (char= ch (code-char 27)) (< (1+ i) n)
                          (char= (char text (1+ i)) #\[))
                     (let ((j (+ i 2)))
                       (loop while (and (< j n) (not (alpha-char-p (char text j)))) do (incf j))
                       (setf i (1+ j)))
                     (progn (write-char ch out) (incf i))))))))

(defun walk-check-text (text history)
  "The lexer, the highlighter and the history suggestion on TEXT."
  (let ((tokens (lex-command-line text)) (at 0))
    (dolist (token tokens)
      (unless (and (<= 0 (token-start token) (token-end token) (length text))
                   (>= (token-start token) at))
        (walk-fail "lexer: token ~s ~d..~d out of order in ~s"
                   (token-type token) (token-start token) (token-end token) text))
      (setf at (token-end token))))
  (let ((shown (highlight-line text)))
    (unless (stringp shown)
      (walk-fail "highlight: not a string for ~s" text))
    (unless (string= (walk-strip-colors shown) text)
      (walk-fail "highlight: the characters of ~s changed: ~s" text (walk-strip-colors shown))))
  (let ((suggestion (history-suggestion text history)))
    (when (and suggestion
               (not (and (> (length suggestion) (length text))
                         (string= text suggestion :end2 (length text)))))
      (walk-fail "history: suggestion ~s does not start with ~s" suggestion text))))

(defun walk-check-completion (text cursor)
  "COMPLETE-LINE at CURSOR: its start is in the word before the cursor and
   its candidates are strings.  The completed text (the first candidate)."
  (multiple-value-bind (start candidates)
      (let ((*package* (find-package '#:cclsh-user))) (complete-line text cursor))
    (unless (and (integerp start) (<= 0 start cursor))
      (walk-fail "completion: start ~s for cursor ~d in ~s" start cursor text))
    (unless (every #'stringp candidates)
      (walk-fail "completion: a candidate that is not a string: ~s" candidates))
    (when candidates
      (concatenate 'string (subseq text 0 start)
                   (line-editor--accept-completion (first candidates))
                   (subseq text cursor)))))

(defun walk-check-editor (editor)
  "The cursor is in the text, on a grapheme boundary."
  (let ((text (clinedi:line-editor-text editor))
        (cursor (clinedi:line-editor-cursor editor)))
    (unless (<= 0 cursor (length text))
      (walk-fail "editor: cursor ~d outside ~s" cursor text))
    (unless (= cursor (clinedi:grapheme-boundary-at-or-after text cursor))
      (walk-fail "editor: cursor ~d inside a grapheme of ~s" cursor text))))

;;; The core walk

(defun walk-core (keys)
  "Feed KEYS, as bytes a terminal sends, to Clinedi's editor."
  (let* ((history (make-array 4 :adjustable t :fill-pointer 0
                                :initial-contents '("" "" "" "")))
         (editor (clinedi:make-line-editor
                  :history #("ls -l" "make check" "echo olá")
                  :history-match-function #'history-search-match-p
                  :keymap *line-editor-keymap*
                  :word-delimiter-mode-p t)))
    (setf (fill-pointer history) 0)
    (with-input-from-string (in (apply #'concatenate 'string keys))
      (loop
        (let ((event (clinedi:read-event :stream in :escape-delay 0)))
          (when (eq event :stream-end) (return))
          (multiple-value-bind (action payload) (clinedi:line-editor-handle-event editor event)
            (walk-check-editor editor)
            (case action
              (:submit
               (unless (zerop (length (clinedi:line-editor-text editor)))
                 (walk-fail "editor: text ~s left after a submit"
                            (clinedi:line-editor-text editor)))
               (vector-push-extend payload history))
              ((:complete :complete-previous)
               (let* ((text (clinedi:line-editor-text editor))
                      (done (walk-check-completion text (clinedi:line-editor-cursor editor))))
                 (when done
                   (clinedi:line-editor-set-text editor done)
                   (walk-check-editor editor)))))
            (walk-check-text (clinedi:line-editor-text editor) history)))))))

;;; The interactive loop

(defun walk-loop (keys)
  "KEYS through CCLSH's whole EDIT-LINE, in a terminal whose size changes."
  (let* ((*walk-state* *walk-size-seed*)
         (input (apply #'concatenate 'string keys))
         (history (make-array 3 :adjustable t :fill-pointer 3
                               :initial-contents '("ls -l" "make check" "echo olá")))
         (sizes (loop repeat 64 collect (cons (+ 2 (walk-random 30)) (+ 4 (walk-random 100)))))
         (lines '()))
    (with-input-from-string (in input)
      (let ((out (make-broadcast-stream)))
        (loop
          (multiple-value-bind (line kind)
              (clinedi:edit-line
               "walk$ "
               :history history
               :history-match-function #'history-search-match-p
               :input-stream in
               :output-stream out
               :terminal-size-function
               (lambda () (let ((s (pop sizes)))
                            (setf sizes (append sizes (list s)))
                            (values (car s) (cdr s))))
               :raw-mode-function (constantly t)
               :restore-function (constantly nil)
               :highlight-function (lambda (text) (walk-check-text text history) (highlight-line text))
               :completion-function
               (lambda (text cursor)
                 (walk-check-completion text cursor)
                 (let ((*package* (find-package '#:cclsh-user))) (complete-line text cursor)))
               :common-prefix-function #'completion--common-prefix
               :completion-accept-function #'line-editor--accept-completion
               :suggestion-function #'history-suggestion
               :keymap *line-editor-keymap*
               :word-delimiter-mode-p t
               :keyboard-enhancement-p nil
               :bracketed-paste-p nil)
            (when (eq kind :line)
              (when (find-if (lambda (ch) (and (< (char-code ch) 32)
                                               (not (member ch '(#\Newline #\Tab)))))
                             line)
                (walk-fail "loop: the line ~s holds a terminal control" line))
              (vector-push-extend line history)
              (push line lines))
            (when (eq kind :eof) (return))
            (unless (listen in) (return))))))
    lines))

;;; The quoting walk: a word escaped as completion inserts it must come
;;; back from the command line as the same word

(defparameter *walk-word-characters*
  (concatenate 'string "az09 -._/~*?[]{}$=\\\"'|&;<>()#`!,:%^+@"
               "éñα中🙂" (string (code-char #x301)) (string (code-char 9))
               (string (code-char 27)) (string (code-char 7)) (string (code-char 160))))

(defun walk-word ()
  (let ((n (1+ (walk-random 8))))
    (coerce (loop repeat n collect (walk-pick *walk-word-characters*)) 'string)))

(defun walk-quote (words)
  "WORDS (strings) escaped and joined by spaces must expand back to WORDS."
  (let* ((line (format nil "~{~a~^ ~}" (mapcar #'completion--escape words)))
         (back (let ((*package* (find-package '#:cclsh-user))) (command-line-words line))))
    (unless (equal back words)
      (walk-fail "quoting: ~s escaped as ~s comes back as ~s" words line back))))

;;; The history walk: entries as HISTORY-APPEND writes them (PRIN1, a
;;; line each), with damaged lines between them; every entry must load,
;;; in order.  Damage here never opens a string or a |...| symbol: those
;;; swallow the lines after them without an error, and no reader can tell.

(defparameter *walk-damage*
  (list "))" "#.(+ 1 2)" "#<x>" "(1 2" "#\\" "#:" "1/0" ",x" "#+" (list 255) (list 192 32) (list 0)))

(defun walk-history (entries)
  "ENTRIES: strings, or damage (from *WALK-DAMAGE*) as (:damage X)."
  (let* ((dir (concatenate 'string (sb-posix:mkdtemp "/tmp/cclsh-walk-history-XXXXXX") "/"))
         (old (sb-posix:getenv "XDG_CONFIG_HOME"))
         (want (remove-if-not #'stringp entries)))
    (unwind-protect
         (progn
           (sb-posix:setenv "XDG_CONFIG_HOME" dir 1)
           (ensure-directories-exist (history-file))
           (with-open-file (s (history-file) :direction :output :element-type '(unsigned-byte 8)
                                             :if-exists :supersede)
             (dolist (e entries)
               (let ((bytes (if (stringp e)
                                ;; as sbcl-sh-1.38 writes it, with its folder, or as before
                                (sb-ext:string-to-octets
                                 (if (evenp (length e))
                                     (format nil "~s ~s" e (concatenate 'string "/tmp/" e))
                                     (prin1-to-string e))
                                 :external-format :utf-8)
                                (let ((d (second e)))
                                  (if (stringp d) (sb-ext:string-to-octets d :external-format :utf-8)
                                      (coerce d '(vector (unsigned-byte 8))))))))
                 (write-sequence bytes s)
                 (write-byte 10 s))))
           (history-load)
           (let ((got (coerce *history* 'list))
                 (expected (let ((acc nil))
                             (dolist (e want (nreverse acc))
                               (unless (and acc (string= e (first acc))) (push e acc))))))
             (unless (equal got expected)
               (walk-fail "history: ~s loaded as ~s" entries got))))
      (if old (sb-posix:setenv "XDG_CONFIG_HOME" old 1) (sb-posix:unsetenv "XDG_CONFIG_HOME"))
      (uiop:delete-directory-tree (pathname dir) :validate t :if-does-not-exist :ignore))))

;;; The folder of a walk: files with spaces and accents, and a makefile

(defun walk-folder ()
  (let ((dir (concatenate 'string (sb-posix:mkdtemp "/tmp/cclsh-walk-XXXXXX") "/")))
    (dolist (name '("alpha.txt" "beta file.txt" "olá.txt" "中文.md" "dir/inner.txt"
                    "Makefile"))
      (let ((path (concatenate 'string dir name)))
        (ensure-directories-exist path)
        (with-open-file (s path :direction :output :if-exists :supersede :external-format :utf-8)
          (when (string= name "Makefile")
            (format s "all: build~%build:~%~a@true~%check-é:~%~a@true~%" #\Tab #\Tab)))))
    dir))

;;; Running, shrinking

(defun walk-run (kind keys)
  "NIL when the walk passes, else what broke."
  (handler-case (progn (case kind (:core (walk-core keys)) (:loop (walk-loop keys))
                         (:quote (walk-quote keys)) (:history (walk-history keys)))
                       nil)
    (walk-broken (c) (walk-broken-what c))
    (error (c) (format nil "error: ~a" c))))

(defun walk-shrink (kind keys why)
  "Remove keys, a chunk at a time, while the walk still breaks."
  (let ((chunk (max 1 (floor (length keys) 2))))
    (loop while (>= chunk 1)
          do (let ((removed nil) (i 0))
               (loop while (< i (length keys))
                     do (let ((trial (append (subseq keys 0 i)
                                             (subseq keys (min (length keys) (+ i chunk))))))
                          (if (and trial (walk-run kind trial))
                              (setf keys trial removed t)
                              (incf i chunk))))
               (unless removed (setf chunk (floor chunk 2))))))
  (values keys (walk-run kind keys) why))

(defun walk-main (seed walks nkeys)
  (let ((dir (walk-folder)) (failed nil))
    (unwind-protect
         (let ((*default-pathname-defaults* (pathname dir)))
           (sb-posix:chdir dir)
           (dotimes (w walks)
             (dolist (kind '(:core :loop :quote :history))
               (setf *walk-state* (+ (* 2 (+ seed w)) (if (eq kind :core) 0 1))
                     *walk-size-seed* (+ 1000003 (+ seed w)))
               (let* ((keys (case kind
                              (:quote (loop repeat (1+ (walk-random 6)) collect (walk-word)))
                              (:history (loop repeat (1+ (walk-random 12))
                                              collect (if (< (walk-random 10) 3)
                                                          (list :damage (walk-pick *walk-damage*))
                                                          (substitute #\a #\" (substitute #\a #\| (walk-word))))))
                              (t (walk-keys nkeys))))
                      (why (walk-run kind keys)))
                 (when why
                   (setf failed t)
                   (format t "FAIL ~(~a~) walk seed ~d: ~a~%" kind (+ seed w) why)
                   (multiple-value-bind (short why2) (walk-shrink kind keys why)
                     (format t "  shortest keys (~d): ~s~%  what breaks: ~a~%" (length short) short why2))
                   (return-from walk-main nil)))))
           (format t "PASS random walks: ~d walks of ~d keys (the editor, the whole line loop), and of quoting and history loading, seeds ~d-~d~%"
                   walks nkeys seed (+ seed walks -1))
           t)
      (uiop:delete-directory-tree (pathname dir) :validate t :if-does-not-exist :ignore)
      (when failed nil))))

(let* ((args (rest sb-ext:*posix-argv*))
       (seed (if args (parse-integer (first args)) 1))
       (walks (if (rest args) (parse-integer (second args)) 40))
       (nkeys (if (cddr args) (parse-integer (third args)) 300)))
  (sb-ext:exit :code (if (walk-main seed walks nkeys) 0 1)))
