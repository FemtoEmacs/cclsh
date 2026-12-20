;;;; -- Backdoor: session recording for bug hunting --
;;;
;;; (backdoor) toggles a recording of the current shell session. Every
;;; dispatched line is written to ~/.cclsh/recordings/ as one readable
;;; s-expression: the input, its kind, the directory it ran in, its exit
;;; status and duration, what Lisp code printed on *standard-output* and
;;; *error-output*, and the job table afterwards. External programs write
;;; straight to the terminal and are not copied. (backdoor-replay FILE)
;;; runs a recording again and reports where the statuses or the Lisp
;;; output differ, so a bug seen once can be reproduced by Claude, Codex
;;; or a person. Recording is per session; every shell starts with it off.
;;; In an interactive shell each entry also has :KEYS, the keys typed for
;;; the line, so a line that differs from what the screen showed can be
;;; traced to the key that changed it.

(in-package #:cclsh)

(defstruct (backdoor-recording (:constructor backdoor--make-recording))
  "An open recording: its file, stream, entry count and settings."
  (path "" :type string)
  (stream nil)
  (count 0 :type fixnum)
  (max-output 65536 :type fixnum))

(defparameter *backdoor-default-configuration*
  ";;; cclsh backdoor settings, read each time (backdoor) starts a recording.
;;; Recordings go to the recordings/ folder beside this file.
(:max-output 65536         ; characters of output and of errors kept per line
 :record-environment nil)  ; T also stores the environment in each header
"
  "Text of the configuration file written when none exists.")

;;; Files and folders

(defun backdoor-directory ()
  "The backdoor folder, ~/.cclsh/, as a string with a trailing slash."
  (concatenate 'string (home-directory) "/.cclsh/"))

(defun backdoor-recordings-directory ()
  "The folder holding recordings, ~/.cclsh/recordings/."
  (concatenate 'string (backdoor-directory) "recordings/"))

(defun backdoor-configuration-file ()
  "The settings file, ~/.cclsh/backdoor.lisp."
  (concatenate 'string (backdoor-directory) "backdoor.lisp"))

(defun backdoor--ensure-private-directory (directory)
  "Create DIRECTORY when missing and keep it private (mode 0700)."
  (ensure-directories-exist directory)
  (path-set-mode directory #o700)
  directory)

(defun backdoor--ensure-configuration ()
  "Write the default settings file when there is none."
  (let ((path (backdoor-configuration-file)))
    (unless (probe-file path)
      (with-open-file (stream path :direction :output
                                   :if-does-not-exist :create
                                   :external-format ':utf-8)
        (write-string *backdoor-default-configuration* stream))
      (path-set-mode path #o600))
    path))

(defun backdoor--configuration ()
  "The settings as a property list. An unreadable or malformed file is
   reported and the defaults are used, so a typo never blocks recording."
  (let ((path (backdoor-configuration-file)))
    (handler-case
        (let ((settings (with-open-file (stream path :external-format ':utf-8)
                          (with-standard-io-syntax
                            (let ((*read-eval* nil))
                              (read stream))))))
          (unless (and (listp settings)
                       (evenp (length settings))
                       (integerp (getf settings :max-output 65536))
                       (plusp (getf settings :max-output 65536)))
            (error "expected (:max-output N :record-environment T-or-NIL)"))
          settings)
      (error (condition)
        (format *error-output* "~a~%"
                (ansi-colorize (format nil "backdoor: ignoring ~a: ~a"
                                       path (backdoor--condition-text condition))
                               ':red))
        (force-output *error-output*)
        nil))))

(defun backdoor--timestamp (&optional (separators t))
  "The local time as 2026-12-14T10:02:03, or 20261214-100203 when
   SEPARATORS is false (for file names)."
  (multiple-value-bind (second minute hour day month year)
      (decode-universal-time (get-universal-time))
    (if separators
        (format nil "~4,'0d-~2,'0d-~2,'0dT~2,'0d:~2,'0d:~2,'0d"
                year month day hour minute second)
        (format nil "~4,'0d~2,'0d~2,'0d-~2,'0d~2,'0d~2,'0d"
                year month day hour minute second))))

(defun backdoor--new-recording-path ()
  "A fresh recording file name: DATE-TIME-PID.sexp."
  (loop for suffix from 0
        for path = (format nil "~a~a-~d~@[-~d~].sexp"
                           (backdoor-recordings-directory)
                           (backdoor--timestamp nil)
                           (ccl::getpid)
                           (and (plusp suffix) suffix))
        unless (probe-file path)
          return path))

;;; Writing entries

(defun backdoor--write (recording entry)
  "Write ENTRY as one readable line and push it to disk at once, so a
   crash or a kill -9 loses nothing already recorded."
  (let ((stream (backdoor-recording-stream recording)))
    (with-standard-io-syntax
      (let ((*print-readably* nil)
            (*print-pretty* nil))
        (prin1 entry stream)))
    (terpri stream)
    (finish-output stream))
  (values))

(defun backdoor--strip-controls (text)
  "TEXT without CSI (ESC [ ... letter) and OSC (ESC ] ... BEL or ESC \\)
   terminal sequences."
  (with-output-to-string (output)
    (let ((index 0)
          (length (length text)))
      (loop while (< index length)
            do (let ((char (char text index))
                     (next (and (< (1+ index) length)
                                (char text (1+ index)))))
                 (cond ((and (char= char #\Esc) (eql next #\[))
                        (let ((end (position-if #'alpha-char-p text
                                                :start (+ index 2))))
                          (setf index (if end (1+ end) length))))
                       ((and (char= char #\Esc) (eql next #\]))
                        (let ((bell (position (code-char 7) text
                                              :start (+ index 2)))
                              (st   (search (coerce '(#\Esc #\\) 'string)
                                            text :start2 (+ index 2))))
                          (setf index
                                (cond ((and bell (or (null st) (< bell st)))
                                       (1+ bell))
                                      (st (+ st 2))
                                      (t length)))))
                       (t
                        (write-char char output)
                        (incf index))))))))

(defun backdoor--strip-fresh-line-markers (text)
  "TEXT without the fish style fresh-line marker that terminal-fresh-line
   writes on a terminal: a ⏎, a run of spaces and a carriage return. The
   marker becomes a newline when output ended mid-line, as on screen."
  (with-output-to-string (output)
    (let ((index 0)
          (length (length text)))
      (loop while (< index length)
            do (let ((char (char text index)))
                 (cond ((char= char (code-char #x23CE))
                        (let ((return (position #\Return text
                                                :start (1+ index))))
                          (cond ((and return
                                      (every (lambda (c) (char= c #\Space))
                                             (subseq text (1+ index) return)))
                                 (when (and (plusp index)
                                            (char/= (char text (1- index))
                                                    #\Newline))
                                   (write-char #\Newline output))
                                 (setf index (1+ return)))
                                (t
                                 (write-char char output)
                                 (incf index)))))
                       ((char= char #\Return)
                        (incf index))
                       (t
                        (write-char char output)
                        (incf index))))))))

(defun backdoor--clean-output (text limit)
  "TEXT as a reader would see it on screen, without terminal control
   sequences or fresh-line markers, cut to LIMIT characters."
  (let ((clean (backdoor--strip-fresh-line-markers
                (backdoor--strip-controls text))))
    (if (> (length clean) limit)
        (concatenate 'string (subseq clean 0 limit) "...[truncated]")
        clean)))

(defun backdoor--job-summary ()
  "The job table as ((id status command) ...)."
  (mapcar (lambda (job)
            (list (job-id job)
                  (ignore-errors (job-refresh job))
                  (job-command job)))
          *jobs*))

(defun backdoor--header ()
  "The first entry of a recording: what was running, where and how."
  (let ((settings (backdoor--configuration)))
    (list* :recording 1
           :cclsh-version *cclsh-version*
           :lisp (format nil "~a ~a" (lisp-implementation-type)
                         (lisp-implementation-version))
           :machine (machine-type)
           :os (software-type)
           :pid (ccl::getpid)
           :started (backdoor--timestamp)
           :cwd (directory-namestring-clean (current-directory))
           :interactive (and (terminal-tty-p) t)
           :term (getenv "TERM")
           :session (and *shell-session* t)
           (when (getf settings :record-environment)
             (list :environment (environment-variables))))))

;;; Capturing one line

(defun backdoor--capture (thunk &key (echo t))
  "Call THUNK with Lisp output and errors also copied into strings; with
   ECHO false they go only to the strings. Returns (values status output
   errors milliseconds)."
  (let* ((output  (make-string-output-stream))
         (errors  (make-string-output-stream))
         (started (get-internal-real-time))
         ;; The real stream goes last: a broadcast stream reports the
         ;; column of its last component, which keeps fresh-line exact.
         (*standard-output* (if echo
                                (make-broadcast-stream output *standard-output*)
                                output))
         (*error-output*    (if echo
                                (make-broadcast-stream errors *error-output*)
                                errors))
         (status (funcall thunk)))
    (values status
            (get-output-stream-string output)
            (get-output-stream-string errors)
            (round (* 1000 (- (get-internal-real-time) started))
                   internal-time-units-per-second))))

(defun backdoor--line-kind (line)
  "The kind of LINE as dispatch sees it: :LISP or :COMMAND."
  (if (line-lisp-p (string-trim *whitespace-characters* line))
      ':lisp
      ':command))

(defun backdoor--call (line thunk)
  "Run THUNK, the dispatch of LINE, recording it when a recording is
   open. Returns THUNK's status."
  (let ((recording *backdoor*)
        (cwd       (ignore-errors
                    (directory-namestring-clean (current-directory)))))
    (if (or (null recording)
            (not (dispatch-line-executable-p line)))
        (funcall thunk)
        (multiple-value-bind (status output errors milliseconds)
            (backdoor--capture thunk)
          ;; The line may itself have stopped this recording.
          (when (and (eq recording *backdoor*)
                     (open-stream-p (backdoor-recording-stream recording)))
            (let ((limit (backdoor-recording-max-output recording)))
              (handler-case
                  (backdoor--write
                   recording
                   (list :entry (incf (backdoor-recording-count recording))
                         :time (backdoor--timestamp)
                         :cwd cwd
                         :kind (backdoor--line-kind line)
                         :input line
                         :keys (and *line-editor-keys*
                                    (backdoor--key-text
                                     *line-editor-keys*))
                         :status status
                         :ms milliseconds
                         :output (backdoor--clean-output output limit)
                         :errors (backdoor--clean-output errors limit)
                         :jobs (backdoor--job-summary)))
                (error (condition)
                  (format *error-output* "~a~%"
                          (ansi-colorize
                           (format nil "backdoor: recording stopped: ~a"
                                   (backdoor--condition-text condition))
                           ':red))
                  (ignore-errors (close (backdoor-recording-stream recording)))
                  (setf *backdoor* nil)))))
          status))))

;;; Keys

(defun backdoor--key-text (keys)
  "KEYS as readable text: printable characters as typed, others
   named in angle brackets, such as <Tab>, <Esc>, <Ret>, <C-k>."
  (with-output-to-string (out)
    (loop for character across keys
          for code = (char-code character)
          do (cond ((= code 9)   (write-string "<Tab>" out))
                   ((= code 13)  (write-string "<Ret>" out))
                   ((= code 10)  (write-string "<LF>" out))
                   ((= code 27)  (write-string "<Esc>" out))
                   ((= code 127) (write-string "<Del>" out))
                   ((< code 32)
                    (format out "<C-~a>" (code-char (+ code 96))))
                   ((char= character #\<) (write-string "<<" out))
                   (t (write-char character out))))))

;;; Turning it on and off

(defun backdoor--start ()
  "Open a new recording and return it."
  (backdoor--ensure-private-directory (backdoor-directory))
  (backdoor--ensure-private-directory (backdoor-recordings-directory))
  (backdoor--ensure-configuration)
  (let* ((settings  (backdoor--configuration))
         (path      (backdoor--new-recording-path))
         (stream    (open path :direction :output
                               :if-does-not-exist :create
                               :if-exists :error
                               :external-format ':utf-8)))
    (path-set-mode path #o600)
    (let ((recording (backdoor--make-recording
                      :path path
                      :stream stream
                      :max-output (getf settings :max-output 65536))))
      (backdoor--write recording (backdoor--header))
      recording)))

(defun backdoor--stop (recording)
  "Write the closing entry of RECORDING and close it."
  (ignore-errors
    (backdoor--write recording
                     (list :end (backdoor--timestamp)
                           :entries (backdoor-recording-count recording))))
  (ignore-errors (close (backdoor-recording-stream recording)))
  (values))

(defun backdoor--condition-text (condition)
  "CONDITION's report on one line."
  (let ((*print-pretty* nil))
    (substitute #\Space #\Newline (princ-to-string condition))))

(defun backdoor--say (control &rest arguments)
  "Announce a backdoor state change on standard error."
  (format *error-output* "~a~%"
          (ansi-colorize (apply #'format nil control arguments) ':yellow))
  (force-output *error-output*)
  (values))

(defcommand backdoor (&optional state)
  "Toggle the session recording used to hunt bugs. While it is on,
   every line, its status, duration, Lisp output and errors go to
   ~/.cclsh/recordings/ (created when missing, private to you).
   (backdoor :on) and (backdoor :off) set the state explicitly; the
   settings live in ~/.cclsh/backdoor.lisp. Replay a recording with
   (backdoor-replay FILE)."
  (let* ((wanted (and state (string-downcase (princ-to-string state))))
         (turn-on (cond ((null wanted) (null *backdoor*))
                        ((string= wanted "on") t)
                        ((string= wanted "off") nil)
                        (t :invalid))))
    (cond ((eq turn-on :invalid)
           (format *error-output* "~a~%"
                   (ansi-colorize
                    (format nil "backdoor: expected on or off, got ~a" state)
                    ':red))
           2)
          ((and turn-on *backdoor*)
           (backdoor--say "backdoor: already recording to ~a"
                          (backdoor-recording-path *backdoor*))
           0)
          (turn-on
           (handler-case
               (progn
                 (setf *backdoor* (backdoor--start))
                 (backdoor--say "backdoor: on, recording to ~a"
                                (backdoor-recording-path *backdoor*))
                 0)
             (error (condition)
               (format *error-output* "~a~%"
                       (ansi-colorize
                        (format nil "backdoor: cannot start: ~a"
                                (backdoor--condition-text condition))
                        ':red))
               1)))
          ((null *backdoor*)
           (backdoor--say "backdoor: already off")
           0)
          (t
           (let ((recording (shiftf *backdoor* nil)))
             (backdoor--stop recording)
             (backdoor--say "backdoor: off, ~d line~:p recorded in ~a"
                            (backdoor-recording-count recording)
                            (backdoor-recording-path recording))
             0)))))

;;; Replay

(defun backdoor--read-recording (path)
  "The entries of the recording at PATH, header first."
  (with-open-file (stream path :external-format ':utf-8)
    (with-standard-io-syntax
      (let ((*read-eval* nil))
        (loop for entry = (read stream nil stream)
              until (eq entry stream)
              collect entry)))))

(defun backdoor--short (text)
  "TEXT cut to 200 characters for a difference report."
  (if (> (length text) 200)
      (concatenate 'string (subseq text 0 200) "...")
      text))

(defcommand backdoor-replay (file)
  "Run the lines of a backdoor recording again in this shell, starting
   from its recorded directory, and print one s-expression per line
   telling whether the status, Lisp output and errors match. Ends with a
   summary and returns 0 when everything matched, 1 otherwise. Lisp
   output of the replayed lines is compared, not shown; external
   programs still print to the terminal. Run it in a fresh shell, for
   instance cclsh -c '(backdoor-replay \"FILE\")', since replayed lines
   change this shell's state."
  (let* ((path    (tilde-expand (princ-to-string file)))
         (entries (handler-case (backdoor--read-recording path)
                    (error (condition)
                      (format *error-output* "~a~%"
                              (ansi-colorize
                               (format nil "backdoor-replay: cannot read ~a: ~a"
                                       path (backdoor--condition-text condition))
                               ':red))
                      (return-from backdoor-replay 1))))
         (header  (find :recording entries :key #'first))
         (lines   (remove-if-not (lambda (entry) (eq (first entry) :entry))
                                 entries))
         (matched 0)
         (differed 0)
         (*backdoor* nil))
    (when (and header (getf header :cwd))
      (cd (getf header :cwd)))
    (dolist (entry lines)
      (let ((input (getf entry :input)))
        (multiple-value-bind (status output errors)
            (backdoor--capture (lambda () (dispatch-line input))
                              :echo nil)
          (let* ((limit  65536)
                 (output (backdoor--clean-output output limit))
                 (errors (backdoor--clean-output errors limit))
                 (same-status (eql status (getf entry :status)))
                 (same-output (equal output (getf entry :output)))
                 (same-errors (equal errors (getf entry :errors))))
            (if (and same-status same-output same-errors)
                (incf matched)
                (incf differed))
            (with-standard-io-syntax
              (let ((*print-readably* nil)
                    (*print-pretty* nil))
                (prin1
                 (append
                  (list :entry (getf entry :entry)
                        :input input
                        :match (and same-status same-output same-errors))
                  (unless same-status
                    (list :status (list (getf entry :status) status)))
                  (unless same-output
                    (list :output (list (backdoor--short (getf entry :output))
                                        (backdoor--short output))))
                  (unless same-errors
                    (list :errors (list (backdoor--short (getf entry :errors))
                                        (backdoor--short errors)))))
                 *standard-output*)
                (terpri *standard-output*)))))))
    (format t "(:replayed ~d :matched ~d :differed ~d)~%"
            (length lines) matched differed)
    (force-output)
    (if (zerop differed) 0 1)))
