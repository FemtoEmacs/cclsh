;;;; -- Line editor adapter --

(in-package #:cclsh)

(defparameter *line-editor-keymap* (clinedi:default-line-editor-keymap)
  "Mutable Clinedi event-to-command keymap used for interactive input.
Startup files may replace this with another CLINEDI:KEYMAP or change bindings
with CLINEDI:KEYMAP-BIND. The default map is private to this CCLSH image.")

(defparameter *line-editor-word-delimiter-mode-p* t
  "Whether Ctrl-word movement and deletion split at word delimiters.

CCLSH enables Clinedi's delimiter-aware word editing by default.")

(defparameter *line-editor-word-delimiters*
  (copy-list clinedi:*default-word-delimiters*)
  "Characters that delimit Ctrl-word movement and deletion.

The default is Clinedi's hyphen, underscore, slash, dot, and colon set.")


(defun line-editor--accept-completion (candidate &optional lisp-p)
  "Return the accepted form of CANDIDATE for insertion into shell input.
   Directory candidates stay open for further path completion. Other unique
   candidates receive the separating space expected by shell input."
  (if (or lisp-p (and (plusp (length candidate))
           (char= (char candidate (1- (length candidate))) #\/)))
      candidate
      (concatenate 'string candidate " ")))

;;; Key logging for the backdoor

(defvar *line-editor-keys* nil
  "When a string with a fill pointer, every character the line
   editor reads is appended to it. The backdoor sets it, so a
   recording shows the keys that produced each line.")

(defclass line-editor--logging-stream
    (trivial-gray-streams:fundamental-character-input-stream)
  ((base :initarg :base :reader line-editor--logging-base))
  (:documentation "An input stream that logs what it delivers."))

(defun line-editor--log-key (character)
  "Append CHARACTER to *LINE-EDITOR-KEYS* and return it."
  (when (and (characterp character) *line-editor-keys*)
    (vector-push-extend character *line-editor-keys*))
  character)

(defmethod trivial-gray-streams:stream-read-char
    ((stream line-editor--logging-stream))
  (line-editor--log-key
   (read-char (line-editor--logging-base stream) nil :eof)))

(defmethod trivial-gray-streams:stream-read-char-no-hang
    ((stream line-editor--logging-stream))
  (line-editor--log-key
   (read-char-no-hang (line-editor--logging-base stream) nil :eof)))

(defmethod trivial-gray-streams:stream-unread-char
    ((stream line-editor--logging-stream) character)
  ;; The editor will read CHARACTER again; log it only once.
  (when (and *line-editor-keys* (plusp (fill-pointer *line-editor-keys*)))
    (vector-pop *line-editor-keys*))
  (unread-char character (line-editor--logging-base stream)))

(defmethod trivial-gray-streams:stream-listen
    ((stream line-editor--logging-stream))
  (listen (line-editor--logging-base stream)))

(defmethod trivial-gray-streams:stream-clear-input
    ((stream line-editor--logging-stream))
  (clear-input (line-editor--logging-base stream)))

(defun line-editor--input-stream ()
  "The editor's input stream, logged while the backdoor records."
  (let ((base (terminal-line-input-stream)))
    (if *line-editor-keys*
        (make-instance 'line-editor--logging-stream :base base)
        base)))

(defun edit-line (prompt &key (history *history*) semantic-prompt-p)
  "Edit one shell input line under PROMPT.
   Return the line and a result kind of :LINE, :ABORT or :EOF."
  (let ((lisp-completion-p nil))
  (clinedi:edit-line
   prompt
   :history history
   :history-match-function #'history-search-match-p
   :input-stream (line-editor--input-stream)
   :terminal-size-function #'terminal-size
   :raw-mode-function #'terminal-raw
   :restore-function #'terminal-restore
   :highlight-function #'highlight-line
   :completion-function
   (lambda (text cursor)
     (setf lisp-completion-p
           (or (line-lisp-p text)
               (let ((token (completion--token-at (lex-command-line text) cursor)))
                 (and token (eq (token-type token) :lisp)))))
     (complete-line text cursor))
   :common-prefix-function #'completion--common-prefix
   :completion-accept-function (lambda (candidate) (line-editor--accept-completion candidate lisp-completion-p))
   :completion-arrangement :grid
   :suggestion-function (lambda (text history)
                          (unless (line-lisp-p text)
                            ;; only commands typed in this folder (history.lisp)
                            (history-suggestion text history (history-directory))))
   :word-delimiter-mode-p *line-editor-word-delimiter-mode-p*
   :word-delimiters *line-editor-word-delimiters*
   :before-prompt-function
   (and semantic-prompt-p
        (lambda (stream)
          (terminal-write-semantic-marker ':prompt-start 0 stream)))
   :after-prompt-function
   (and semantic-prompt-p
        (lambda (stream)
          (terminal-write-semantic-marker ':input-start 0 stream)))
   :keymap *line-editor-keymap*)))
