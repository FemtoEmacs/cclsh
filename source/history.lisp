;;;; -- History persistence --
;;;
;;; History entries are stored one PRIN1ed string per entry, so entries
;;; containing newlines or quotes survive round-trips; since sbcl-sh-1.38
;;; the folder the command was typed in follows on the same line, as a
;;; second string.  Loading reads only those strings (HISTORY--READ-ENTRIES).
;;;
;;; The grey suggestion after the cursor comes only from commands typed in
;;; the current folder (Eduardo, 24 December 2026): make browser-rebuild,
;;; typed in ~/mysand/chezmoi, is not suggested in ~/mysand/paper/zenodo,
;;; and neither is ls demanding/interactions/, a folder of chezmoi.  C-p
;;; and the up arrow still go through the whole history.  Entries of older
;;; files, without a folder, are recalled but never suggested.

(in-package #:cclsh)

(defvar *history* (make-array 0 :adjustable t :fill-pointer t)
  "In-memory command history, oldest entry first.")

(defvar *history-limit* 10000
  "Maximum number of history entries kept on load.")

(defvar *history-folders* (make-hash-table :test 'equal)
  "Folder (as HISTORY-DIRECTORY names it) -> a set (hash table) of the
   commands typed there: what the suggestion may offer in that folder.")

(defun history-directory ()
  "The current folder, as the history records it."
  (ignore-errors (directory-namestring-clean (current-directory))))

(defun history--note-folder (entry folder)
  "Remember that ENTRY was typed in FOLDER."
  (when folder
    (setf (gethash entry (or (gethash folder *history-folders*)
                             (setf (gethash folder *history-folders*)
                                   (make-hash-table :test 'equal))))
          t)))

(defun history-typed-in-p (entry folder)
  "True when ENTRY was typed in FOLDER."
  (let ((commands (gethash folder *history-folders*)))
    (and commands (gethash entry commands))))

(defun history--immediate-duplicate-p (entry history)
  "True when ENTRY repeats HISTORY's newest entry exactly."
  (and (plusp (fill-pointer history))
       (string= entry (aref history (1- (fill-pointer history))))))

(defun config-directory ()
  "Return the cclsh configuration directory as a string with a trailing
   slash, honoring XDG_CONFIG_HOME."
  (let* ((xdg  (getenv "XDG_CONFIG_HOME"))
         (base (if (and xdg (plusp (length xdg)))
                   (if (char= (char xdg (1- (length xdg))) #\/)
                       xdg
                       (concatenate 'string xdg "/"))
                   (namestring (merge-pathnames ".config/"
                                                (user-homedir-pathname))))))
    (concatenate 'string base "cclsh/")))

(defun history-file ()
  "Return the path of the persistent history file."
  (concatenate 'string (config-directory) "history"))

(defun history-suggestion (input &optional (history *history*) folder)
  "Newest entry in HISTORY that starts with nonempty INPUT and has
   more text to suggest. Equal entries are skipped so an older, longer
   command can still match. With FOLDER, only an entry typed in FOLDER
   (the line editor passes the current one)."
  (when (plusp (length input))
    (loop for index downfrom (1- (fill-pointer history)) to 0
          for entry = (aref history index)
          when (and (> (length entry) (length input))
                    (string= input entry :end2 (length input))
                    (or (null folder) (history-typed-in-p entry folder)))
            return entry)))

(defun history-search-match-p (query entry)
  "True when ENTRY contains QUERY using fish-style smart case.
   Lowercase queries ignore case; an uppercase character makes the whole
   query case-sensitive."
  (not (null (search query entry
                     :test (if (find-if #'upper-case-p query)
                               #'char=
                               #'char-equal)))))

(defun history--read-string (stream into)
  "Read the rest of a PRIN1ed string, its opening quote already read, into
   INTO.  False when the stream ends first."
  (setf (fill-pointer into) 0)
  (loop
    (let ((next (read-char stream nil nil)))
      (cond ((null next) (return nil))
            ((char= next #\\)
             (let ((escaped (read-char stream nil nil)))
               (unless escaped (return nil))
               (vector-push-extend escaped into)))
            ((char= next #\") (return t))
            (t (vector-push-extend next into))))))

(defun history--read-entries (stream function)
  "Call FUNCTION on each entry of a history file on STREAM, and its folder
   or NIL: a string as PRIN1 writes it, at the start of a line, and then,
   on the same line, its folder as a second string.  Other lines are
   skipped; an entry not closed before the end is dropped."
  (let ((line-start t)
        (entry (make-array 64 :element-type 'character :adjustable t :fill-pointer 0))
        (folder (make-array 64 :element-type 'character :adjustable t :fill-pointer 0))
        ;; one string for each folder, however many lines name it: a new
        ;; string a line kept 10,000 copies of a few folders (sbcl-sh-1.39)
        (folders (make-hash-table :test 'equal)))
    (loop
      (let ((char (read-char stream nil nil)))
        (cond ((null char) (return))
              ((and line-start (char= char #\"))
               (unless (history--read-string stream entry)
                 (return))
               ;; the folder, if the rest of the line is one: " \"/path\""
               (let ((where nil) (rest (read-char stream nil nil)))
                 (loop while (and rest (char= rest #\Space))
                       do (setf rest (read-char stream nil nil)))
                 (when (and rest (char= rest #\"))
                   (when (history--read-string stream folder)
                     (setf where (or (gethash folder folders)
                                     (let ((copy (copy-seq folder)))
                                       (setf (gethash copy folders) copy)))))
                   (setf rest (read-char stream nil nil)))
                 (funcall function (copy-seq entry) where)
                 ;; the rest of the line belongs to no entry
                 (loop until (or (null rest) (char= rest #\Newline))
                       do (setf rest (read-char stream nil nil))))
               (setf line-start t))
              (t (setf line-start (char= char #\Newline))))))))

(defun history-load ()
  "Load persisted history into *HISTORY*. Unreadable content is
   silently ignored; only the newest *HISTORY-LIMIT* entries are kept.
   Loading is bounded, so a large history file does not accumulate an
   unbounded intermediate list."
  (setf (fill-pointer *history*) 0)
  (let ((entries (structlisp:make-deque
                  :maximum-count *history-limit*)))
    ;; The file is read as HISTORY-APPEND writes it: entries are strings
    ;; printed by PRIN1, each starting a line, with \" and \\ escaped.  It
    ;; was read with READ, and one damaged entry -- ")" or "#." from a
    ;; damaged write, an unclosed "(", "#+" that silently swallowed the next
    ;; entry, a byte that is not UTF-8 -- ended the loading: every later
    ;; entry was lost, at every start (regression history-load-skips-damage,
    ;; found by tests/random-walk.lisp).  Now a line that does not start an
    ;; entry is skipped, an entry cut short at the end is dropped, and a byte
    ;; that is not UTF-8 reads as U+FFFD.  Nothing is evaluated or interned.
    (handler-case
        (with-open-file (stream (history-file)
                                :direction :input
                                :if-does-not-exist nil
                                :external-format #+sbcl '(:utf-8 :replacement #\ufffd)
                                                 #-sbcl ':utf-8)
          (when stream
            (history--read-entries
             stream (lambda (entry folder)
                      (structlisp:deque-push-back entries (cons entry folder))))))
      (error () nil))
    ;; Older history files can contain repeats from earlier cclsh releases or
    ;; concurrent shells. Keep nonconsecutive repeats, but collapse a run so
    ;; partial history traversal never makes the user walk the same command.
    (clrhash *history-folders*)
    (loop for (entry . folder) across (structlisp:deque->vector entries)
          do (history--note-folder entry folder)
          unless (history--immediate-duplicate-p entry *history*)
            do (vector-push-extend entry *history*)))
  (values))

(defvar *history-write-lock* (ccl:make-lock "shell history append")
  "Keep records from sessions in one image from interleaving on disk.")

(defun history-append (entry)
  "Record ENTRY in memory and append it to the history file. Blank
   entries and immediate duplicates are skipped."
  (let ((trimmed (string-trim *whitespace-characters* entry))
        (folder (history-directory)))
    ;; a repeat is still recorded when it is the first in this folder
    (when (and (plusp (length trimmed))
               (not (and (history--immediate-duplicate-p entry *history*)
                         (history-typed-in-p entry folder))))
      (unless (history--immediate-duplicate-p entry *history*)
        (vector-push-extend entry *history*))
      (history--note-folder entry folder)
      (handler-case
          (ccl:with-lock-grabbed (*history-write-lock*)
            (ensure-directories-exist (config-directory))
            (path-set-mode (config-directory) #o700)
            (let ((descriptor
                    (fd-open-output (history-file)
                                    :append t
                                    :mode #o600)))
              (unwind-protect
                  (progn
                    (fd-set-mode descriptor #o600)
                    (let ((stream (fd-output-stream descriptor)))
                      (setf descriptor nil)
                      (with-open-stream (stream stream)
                        (prin1 entry stream)
                        (when folder
                          (write-char #\Space stream)
                          (prin1 folder stream))
                        (terpri stream))))
                (when descriptor
                  (fd-close descriptor)))))
        (error () nil))))
  (values))
