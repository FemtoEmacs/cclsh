;;;; -- Main loop --
;;;
;;; Startup, the read loop with Lisp continuation lines, and the entry
;;; points for a REPL session and the saved application. The saved
;;; application is written to survive login shell duty: plain -c is safe
;;; for ssh, scp, rsync and git, -lc provides configured one-shots, unknown
;;; flags are ignored instead of refusing to start, a broken startup file or
;;; history never prevents a prompt, and CCLSH_SAFE=1 skips user state.

(in-package #:cclsh)

(defparameter *cclsh-version* "2.0.0"
  "The cclsh version reported by --version.")

(defparameter +launcher-path-variable+ "CCLSH_LAUNCHER_PATH"
  "Environment variable used by a release launcher to preserve its path.")

(defvar *cclsh-build-commit* nil
  "Git commit the running binary was built from, stamped into the
   image by scripts/build.lisp. NIL in plain REPL sessions.")

(defvar *cclsh-build-clinedi-commit* nil
  "Clinedi commit included in the running binary, stamped into the
   image by scripts/build.lisp. NIL in plain REPL sessions.")

(defvar *cclsh-build-structlisp-commit* nil
  "StructLisp commit included in the running binary, stamped into the
   image by scripts/build.lisp. NIL in plain REPL sessions.")

(defvar *cclsh-build-cl-colorist-commit* nil
  "cl-colorist commit included in the running binary, stamped into the
   image by scripts/build.lisp. NIL in plain REPL sessions.")

(defvar *cclsh-build-colorlisp-commit* nil
  "ColorLisp commit included in the running binary, stamped into the
   image by scripts/build.lisp. NIL in plain REPL sessions.")

(defvar *cclsh-build-colordiff-commit* nil
  "Colordiff commit included in the running binary, stamped into the
   image by scripts/build.lisp. NIL in plain REPL sessions.")

(defun terminal--encoding-leaves (&rest roots)
  "Return the distinct base streams below composite stream ROOTS."
  (let ((pending (copy-list roots))
        (seen nil)
        (leaves nil))
    (loop while pending
          for stream = (pop pending)
          unless (member stream seen :test #'eq)
            do (push stream seen)
               (cond ((typep stream 'synonym-stream)
                      (push (symbol-value (synonym-stream-symbol stream))
                            pending))
                     ((typep stream 'two-way-stream)
                      (push (two-way-stream-input-stream stream) pending)
                      (push (two-way-stream-output-stream stream) pending))
                     ((typep stream 'echo-stream)
                      (push (echo-stream-input-stream stream) pending)
                      (push (echo-stream-output-stream stream) pending))
                     ((typep stream 'broadcast-stream)
                      (setf pending
                            (append (broadcast-stream-streams stream)
                                    pending)))
                     ((typep stream 'concatenated-stream)
                      (setf pending
                            (append (concatenated-stream-streams stream)
                                    pending)))
                     (t
                      (push stream leaves))))
    (nreverse leaves)))

(defun terminal-encoding-setup ()
  "Make UTF-8 the default and switch every terminal stream to it."
  #+ccl
  (progn
    (setf ccl:*default-file-character-encoding* ':utf-8
          ccl:*default-external-format*
          '(:character-encoding :utf-8 :line-termination :unix)
          ccl:*terminal-character-encoding-name* ':utf-8)
    (let ((format (make-external-format :character-encoding ':utf-8
                                        :line-termination   ':unix)))
      (dolist (stream (terminal--encoding-leaves
                       *terminal-io* *standard-input*
                       *standard-output* *error-output*))
        (setf (stream-external-format stream) format))))
  #+sbcl
  (setf sb-ext:*default-external-format* :utf-8)
  (values))

(defvar *lean-directory* nil
  "The folder of the lean program that make found when it built cclsh,
   or NIL. Lean checks the theorems in Lean/ that show cclsh is
   correct, so cclsh puts this folder in PATH.")

(defun environment--path-directories (path)
  "The directories of the PATH string PATH, without trailing slashes."
  (loop for start = 0 then (1+ end)
        for end = (position *path-list-separator* path :start start)
        collect (string-right-trim "/" (subseq path start end))
        while end))

(defun environment-add-lean ()
  "Append *LEAN-DIRECTORY* to PATH when it exists and is not there
   yet. Appending keeps every folder the user chose ahead of it."
  (let ((directory *lean-directory*)
        (path      (getenv "PATH")))
    (when (and directory
               (plusp (length directory))
               (ignore-errors (uiop:directory-exists-p directory))
               (not (and path
                         (member (string-right-trim "/" directory)
                                 (environment--path-directories path)
                                 :test #'string=))))
      (setenv "PATH" (if (and path (plusp (length path)))
                         (concatenate 'string path
                                      (string *path-list-separator*)
                                      directory)
                         directory))))
  (values))

(defun environment-setup ()
  "Prepare process environment variables for the shell and its children."
  (setenv "PWD" (directory-namestring-clean (current-directory)))
  (environment-add-lean)
  (values))

(defun startup-file ()
  "Prefer ~/.cclshrc; fall back to the previous XDG startup.lisp file."
  (let ((rc (merge-pathnames ".cclshrc" (user-homedir-pathname))))
    (if (probe-file rc)
        (namestring rc)
        (concatenate 'string (config-directory) "startup.lisp"))))

(defun inherit-path-from-shell (shell &key (login t))
  "Import another shell's PATH without giving away this terminal.
With LOGIN NIL read interactive settings, such as bash's .bashrc."
  (let* ((tty (terminal-tty-p))
         (attributes (and tty (terminal-attributes)))
         (foreground (and tty (terminal-current-foreground))))
    (unwind-protect
         (startup--read-shell-path shell login)
      ;; An interactive child may use /dev/tty even with redirected streams.
      ;; Reclaim the previous foreground group before reading the next key.
      (when foreground
        (terminal-foreground-checked foreground :operation "restore after PATH import"))
      (terminal-attributes-apply attributes))))

(defun startup--read-shell-path (shell login)
  "Read a framed PATH response using this tab's current environment.
The shell runs as an ordinary foreground job, through the same job
control as a typed command: an interactive zsh or bash may claim the
terminal while it reads its startup files, and the job machinery gives
the terminal back to CCLSH when it ends. Run with a private process
group instead, such a shell is stopped by SIGTTOU or SIGTTIN and never
answers, and CCLSH hangs before its first prompt."
  (when (shell--path-references-executable-p shell (shell--invocation-path))
    (error "Choose zsh or bash as the PATH source, rather than CCLSH itself."))
  (multiple-value-bind (text status)
      ;; The import is not a command of the user's: keep its status out
      ;; of *LAST-STATUS* and out of the status of the calling Lisp line.
      (let ((*last-status* *last-status*)
            (*lisp-dispatch-status-cell* nil))
        (pipeline-capture
         (list (list (namestring shell)
                     (if login "-lic" "-ic")
                     "printf '\\000CCLSH-PATH\\000%s\\000' \"$PATH\"")
               (list "merge-error"))))
    (unless (eql status 0)
      (error "Cannot import PATH from ~a (exit ~a): ~a" shell status text))
    (let* ((marker (format nil "~cCCLSH-PATH~c" (code-char 0) (code-char 0)))
           (begin (search marker text :from-end t))
           (start (and begin (+ begin (length marker))))
           (end (and start (position (code-char 0) text :start start))))
      (unless end
        (error "~a did not return PATH; check its startup files." shell))
      (setenv "PATH" (subseq text start end)))))

(defun configure-startup (preferred-shell)
  "Create ~/.cclshrc once, preserving existing configuration.
Record a PATH import rather than a snapshot that becomes stale."
  (let* ((home (user-homedir-pathname))
         (rc (merge-pathnames ".cclshrc" home))
         (legacy (concatenate 'string (config-directory) "startup.lisp")))
    (when (probe-file rc) (return-from configure-startup nil))
    (let* ((shell
             (or (and preferred-shell
                      (member (pathname-name preferred-shell)
                              '("zsh" "bash" "sh" "dash" "ksh") :test #'equal)
                      (probe-file preferred-shell)
                      preferred-shell)
                 (and (probe-file (merge-pathnames ".zshrc" home))
                      (find-if #'probe-file '("/bin/zsh" "/usr/bin/zsh")))
                 (find-if #'probe-file '("/bin/bash" "/bin/zsh" "/bin/sh"))))
           (bash-rc (and shell (string= (pathname-name shell) "bash")
                         (probe-file (merge-pathnames ".bashrc" home))))
           (old (when (probe-file legacy) (uiop:read-file-string legacy)))
           (contents
             (with-output-to-string (out)
               (format out ";;; CCLSH configuration. Edit this file; make preserves it.~%")
               (format out "(in-package #:cclsh-user)~%~%")
               (when shell
                 (format out ";;; Reuse this shell's PATH whenever CCLSH starts.~%")
                 (format out "(inherit-path-from-shell ~s~a)~%"
                         shell (if bash-rc " :login nil" "")))
               (when old
                 (format out "~%;;; Settings copied from the previous startup file.~%~a~%" old)))))
      (with-open-file (out rc :direction :output :if-exists nil
                             :if-does-not-exist :create :external-format :utf-8)
        (when out
          #+sbcl (sb-posix:chmod (namestring rc) #o600)
          (write-string contents out)
          (format t "Created ~a~@[ (PATH from ~a)~]~%" rc shell)
          t)))))

(defvar *startup-load-lock* (ccl:make-lock "shell startup loading")
  "Serialize startup files that may define shared Lisp functions.")

(defun startup-load ()
  "Load ~/.cclshrc, or the legacy startup.lisp when the rc file is absent.
Errors are reported without preventing the shell from starting."
  (let ((file (startup-file)))
    (when (probe-file file)
      (handler-case
          (ccl:with-lock-grabbed (*startup-load-lock*)
            (load file :verbose nil :external-format ':utf-8))
        (serious-condition (condition)
          (dispatch-report-error condition)))))
  (values))

(defun shell-safe-mode-p ()
  "True when CCLSH_SAFE is set, which skips user startup files and history."
  (let ((value (getenv "CCLSH_SAFE")))
    (and value (plusp (length value)) t)))


;;; Reading complete inputs

(defun shell-read-interactive (duration-milliseconds)
  "Read one complete input with the line editor, following unfinished
   Lisp forms onto continuation lines. Returns (values line kind)."
  ;; While the backdoor records, log the keys of this input.
  (setf *line-editor-keys*
        (and *backdoor*
             (make-array 0 :element-type 'character
                           :adjustable t :fill-pointer 0)))
  (multiple-value-bind (rows columns)
      (terminal-size)
    (declare (ignore rows))
    (terminal-fresh-line)
    (let ((prompt (prompt-render *last-status* duration-milliseconds columns)))
      (multiple-value-bind (line kind)
          (edit-line prompt :semantic-prompt-p t)
        (if (not (eq kind ':line))
            (values line kind)
            (let ((accumulated line))
              (loop while (input-line-open-p accumulated)
                    do (multiple-value-bind (continuation continuation-kind)
                           (edit-line (ansi-colorize "... " ':bright-black))
                         (unless (eq continuation-kind ':line)
                           (return-from shell-read-interactive
                             (values nil ':abort)))
                         (setf accumulated
                               (input-line-join accumulated continuation))))
              (values accumulated ':line)))))))

(defun shell-read-plain (&optional (stream *standard-input*))
  "Read one complete input from STREAM without the editor, for piped
   input, scripts and -c strings. Returns (values line kind)."
  (let ((line (read-line stream nil nil)))
    (if (null line)
        (values nil ':eof)
        (let ((accumulated line))
          (loop while (input-line-open-p accumulated)
                do (let ((continuation (read-line stream nil nil)))
                     (when (null continuation)
                       (return))
                     (setf accumulated
                           (input-line-join accumulated continuation))))
          (values accumulated ':line)))))


;;; Entry points

(defun main ()
  "Run the shell until exit or end of input. Iteration errors are
   reported and survived; only a long unbroken run of failures makes
   the shell give up, so a login session is never lost to one bad
   prompt render or a flaky read. Piped input is a stateless scripting
   mode and therefore skips startup.lisp and history."
  (terminal-encoding-setup)
  (if *terminal-control-signals-active*
      (shell--main)
      (with-terminal-control-signals
        (shell--main))))

(defun shell--main ()
  "Run the initialized shell loop for MAIN."
  (terminal-shell-attributes-save)
  (environment-setup)
  (quicklisp-packaged-setup)
  (let ((safe        (shell-safe-mode-p))
        (interactive (terminal-tty-p)))
    (when (and interactive (not safe))
      (quicklisp-packaged-user-setup))
    (when (and interactive (not safe))
      (history-load))
    (let ((*package* (find-package '#:cclsh-user))
          (duration  0)
          (failures  0))
      (environment-package-sync)
      (when (and interactive (not safe))
        (startup-load))
      (loop
        (catch 'cclsh-toplevel
          (handler-case
              (let ((*break-hook* (lambda (&rest arguments)
                                    (declare (ignore arguments))
                                    (setf *last-status* 1)
                                    (terminal-finish-semantic-command 1)
                                    (throw 'cclsh-toplevel nil))))
                (multiple-value-bind (line kind)
                    (if interactive
                        (progn
                          (jobs-notify)
                          (terminal-finish-semantic-command *last-status*)
                          (shell-read-interactive duration))
                        (shell-read-plain))
                  (ecase kind
                    (:eof
                     (let ((*jobs-exit-confirmed*
                             (shiftf *jobs-exit-warned* nil)))
                       (if (jobs-exit-blocked-p)
                           (setf *last-status* 1)
                           (shell-quit *last-status*))))
                    (:abort
                     (setf *last-status* 130))
                    (:line
                     (when (and interactive (not safe))
                       (history-append line))
                     (let ((executable-p (dispatch-line-executable-p line)))
                       (when (and interactive executable-p)
                         (terminal-write-semantic-marker ':execution-start)
                         (setf *semantic-command-marker-active* t))
                       (let ((started (get-internal-real-time)))
                         (dispatch-line line)
                         (setf duration
                               (round (* 1000 (- (get-internal-real-time)
                                                 started))
                                      internal-time-units-per-second)))
                       (when (and interactive executable-p)
                         (terminal-finish-semantic-command *last-status*)))))
                (setf failures 0)))
            (serious-condition (condition)
              (terminal-restore)
              (terminal-finish-semantic-command 1)
              (dispatch-report-error condition)
              (incf failures)
              (when (>= failures 25)
                (format *error-output*
                        "cclsh: too many consecutive errors, giving up~%")
                (shell-quit 70)))))))))


;;; Command line arguments

(defun shell--execute-command-string (command &key configured-p)
  "Run COMMAND as one shell input and exit with its status.
   Plain -c skips startup.lisp and history so user state cannot break
   remote access. When CONFIGURED-P is true, load startup.lisp first;
   CCLSH_SAFE still suppresses it. Command mode never loads history."
  (terminal-encoding-setup)
  (terminal-shell-attributes-save)
  (environment-setup)
  (quicklisp-packaged-setup)
  (let ((*package* (find-package '#:cclsh-user)))
    (environment-package-sync)
    (when (and configured-p (not (shell-safe-mode-p)))
      (quicklisp-packaged-user-setup)
      (startup-load))
    (shell--dispatch-stream (make-string-input-stream command)))
  (shell-quit *last-status*))

(defun shell--dispatch-stream (stream)
  "Dispatch every complete input read from STREAM, one line (or one
   multi-line Lisp form) at a time, as piped input is. The shell's own
   *STANDARD-INPUT* stays the process input, so Lisp code and commands
   that read it never consume the remaining script."
  (loop
    (multiple-value-bind (line kind)
        (shell-read-plain stream)
      (when (eq kind ':eof)
        (return))
      (dispatch-line line)))
  (values))

(defcommand shell-source (file &rest arguments)
  "Run the cclsh script FILE in the current shell, so its cd, export and
   Lisp definitions stay in effect. ARGUMENTS replace *ARGV* while it
   runs. Returns the status of the last line run."
  (let ((path (tilde-expand (princ-to-string file))))
    (handler-case
        (with-open-file (stream path
                                :direction :input
                                :external-format ':utf-8)
          (let ((*argv* (if arguments
                            (list* path (mapcar #'princ-to-string arguments))
                            *argv*)))
            (setf *last-status* 0)
            (shell--dispatch-stream stream)
            *last-status*))
      (file-error ()
        (format *error-output* "~a~%"
                (ansi-colorize (format nil "source: cannot read ~a" path)
                               ':red))
        (force-output *error-output*)
        1))))

(command-register-name "source" 'shell-source)
(command-register-name "." 'shell-source)

(defun shell--snippet-stream (path)
  "Open the snippet file at PATH, or report it and return NIL."
  (handler-case (open path :direction :input :external-format ':utf-8)
    (file-error ()
      (format *error-output* "~a~%"
              (ansi-colorize (format nil "snippet: cannot read ~a" path)
                             ':red))
      (force-output *error-output*)
      nil)))

(defcommand shell-snippet (file)
  "Run the Lisp snippet FILE inside this shell. Its forms are read in
   the CCLSH package, so cclsh's own functions need no prefix, and they
   run in the shell's environment: folder, variables, jobs and
   definitions. Values are not printed. The value of the last form is
   kept in *SNIPPET*; when it is a function, such as a closure over the
   snippet's examples, it is called with no arguments."
  (let* ((path   (tilde-expand (princ-to-string file)))
         (stream (shell--snippet-stream path)))
    (if (null stream)
        1
        (unwind-protect
             (let ((*package* (find-package '#:cclsh))
                   (eof       (list nil))
                   (value     nil))
               (loop for form = (read stream nil eof)
                     until (eq form eof)
                     do (setf value (eval form)))
               (setf *snippet* value)
               (when (functionp value)
                 (funcall value))
               0)
          (close stream)))))

(command-register-name "snippet" 'shell-snippet)

(defun snippet (file)
  "Run the Lisp snippet FILE inside this shell; see the snippet command."
  (shell-snippet file))

(defun shell--run-script (path arguments)
  "Run the file at PATH as a cclsh script and exit with the last
   status. Like -c, scripts load no user state; this is also the
   shebang entry point since the kernel passes the script path as the
   first argument. Bind *ARGV* to PATH followed by ARGUMENTS."
  (terminal-encoding-setup)
  (terminal-shell-attributes-save)
  (environment-setup)
  (quicklisp-packaged-setup)
  (let ((*package* (find-package '#:cclsh-user))
        (*argv*    (list* path (copy-list arguments))))
    (environment-package-sync)
    (handler-case
        (with-open-file (stream path
                                :direction :input
                                :external-format ':utf-8)
          (shell--dispatch-stream stream))
      (error (condition)
        (dispatch-report-error condition)
        (shell-quit 127))))
  (shell-quit *last-status*))

(defun shell--short-option-group (argument)
  "Return the option characters in a single-dash ARGUMENT, or NIL.
   Long options, a lone dash and non-option arguments are not groups."
  (when (and (> (length argument) 1)
             (char= (char argument 0) #\-)
             (not (char= (char argument 1) #\-)))
    (subseq argument 1)))

(defun shell--argument-plan (arguments)
  "Decode ARGUMENTS without performing an action.
   Return ACTION, OPERAND, CONFIGURED-P and SCRIPT-ARGUMENTS. ACTION is
   :MAIN, :COMMAND, :MISSING-COMMAND, :MANUAL, :SCRIPT, :CONFIGURE, :VERSION or :HELP.
   For :MANUAL, OPERAND is the list of requested sections or commands.
   Lowercase c selects command mode anywhere in a single-dash group.
   Lowercase l or i in that group, or an earlier group, requests
   startup.lisp for command mode. Other option letters and unknown long
   options are ignored. A double dash ends option parsing."
  (loop with remaining = arguments
        with configured-p = nil
        with options-p = t
        while remaining
        do (let* ((argument (pop remaining))
                  (options  (and options-p
                                 (shell--short-option-group argument))))
             (cond ((and options-p (string= argument "--configure"))
                    (return (values ':configure (pop remaining) nil nil)))
                   ((and options-p (string= argument "--version"))
                    (return (values ':version nil configured-p nil)))
                   ((and options-p (string= argument "--help"))
                    (return (values ':help nil configured-p nil)))
                   ((and options-p (string= argument "--"))
                    (setf options-p nil))
                   ((and options-p (string= argument "help"))
                    (return
                      (values ':manual remaining configured-p nil)))
                   ((and options-p options)
                    (when (or (find #\l options) (find #\i options))
                      (setf configured-p t))
                    (when (find #\c options)
                      (return
                        (if remaining
                            (values ':command (pop remaining)
                                    configured-p nil)
                            (values ':missing-command nil
                                    configured-p nil)))))
                   ((and options-p
                         (plusp (length argument))
                         (char= (char argument 0) #\-))
                    nil)
                   (t
                    (return
                      (values ':script argument configured-p remaining)))))
        finally (return (values ':main nil configured-p nil))))

(defun shell--process-arguments (arguments)
  "Handle command line ARGUMENTS. Returns only when the shell should
   start its normal read loop; command strings, manual requests, --version,
   --help and script files exit the process themselves. Short flags may be
   combined in any order. Unknown flags are deliberately ignored so an
   exotic login invocation cannot lock anyone out."
  (multiple-value-bind (action operand configured-p script-arguments)
      (shell--argument-plan arguments)
    (ecase action
      (:configure
       (configure-startup operand)
       (shell-quit 0))
      (:main
       (values))
      (:command
       (shell--execute-command-string operand :configured-p configured-p))
      (:missing-command
       (format *error-output* "cclsh: -c requires an argument~%")
       (shell-quit 2))
      (:manual
       (terminal-encoding-setup)
       (let ((*package* (find-package '#:cclsh)))
         (shell-quit (apply #'help operand))))
      (:script
       (shell--run-script operand script-arguments))
      (:version
       (format t "cclsh ~a~@[ (~a)~]~@[ (clinedi ~a)~]~
                  ~@[ (structlisp ~a)~]~@[ (cl-colorist ~a)~]~
                  ~@[ (colorlisp ~a)~]~@[ (colordiff ~a)~] (~a ~a)~%"
               *cclsh-version*
               *cclsh-build-commit*
               *cclsh-build-clinedi-commit*
               *cclsh-build-structlisp-commit*
               *cclsh-build-cl-colorist-commit*
               *cclsh-build-colorlisp-commit*
               *cclsh-build-colordiff-commit*
               (lisp-implementation-type)
               (lisp-implementation-version))
       (shell-quit 0))
      (:help
       (format t "usage: cclsh [-il] [-c command] [--] ~
                  [script [argument...]] ~
                  [--version] [--help] [--configure [shell]]~%~
                  cclsh help [section-or-command...]~%~
                  short flags may be combined; -l/-i with -c load ~
                  ~~/.cclshrc~%~
                  use -- help to run a script named help~%")
       (shell-quit 0)))))

(defun shell--executable-path ()
  "Resolved path of the running executable, or NIL."
  (ignore-errors
    (namestring (truename "/proc/self/exe"))))

(defun shell--path-references-executable-p (path executable-path)
  "True when PATH names EXECUTABLE-PATH, including through symlinks."
  (and path
       executable-path
       (or (string= path executable-path)
           (ignore-errors
             (equal (truename path) (truename executable-path))))))

(defun shell--absolute-path-p (path)
  "True when PATH is a nonempty absolute Unix pathname."
  (and path
       (plusp (length path))
       (char= (char path 0) #\/)))

(defun shell--host-arguments ()
  "Return cclsh's executable path followed by its user arguments."
  #+ccl
  ccl:*command-line-argument-list*
  #+sbcl
  (let ((arguments (uiop:command-line-arguments)))
    (when (equal (first arguments) "--")
      (setf arguments (rest arguments)))
    (cons (or (getenv +launcher-path-variable+)
              (first sb-ext:*posix-argv*)
              "cclsh")
          arguments)))

(defun shell--invocation-path
    (&key
       (arguments (shell--host-arguments))
       (launcher-path (getenv +launcher-path-variable+))
       (environment-shell (getenv "SHELL"))
       (executable-path (shell--executable-path)))
  "Stable shell path from a release launcher or argv[0].
   Traditional login programs replace argv[0] with a dash-prefixed name;
   in that case use an absolute SHELL only when it names this executable."
  (let ((argument (first arguments)))
    (cond ((shell--absolute-path-p launcher-path)
           launcher-path)
          ((and argument
                (plusp (length argument))
                (char= (char argument 0) #\/)
                (shell--path-references-executable-p
                 argument executable-path))
           argument)
          ((and argument
                (plusp (length argument))
                (char= (char argument 0) #\-)
                environment-shell
                (plusp (length environment-shell))
                (char= (char environment-shell 0) #\/)
                (shell--path-references-executable-p
                 environment-shell executable-path))
           environment-shell)
          (t
           nil))))

#+ccl
(defun shell-toplevel ()
  "Entry point for the saved cclsh application."
  (let ((worker-descriptor (getenv +prewarm-worker-fd-variable+))
        (arguments (rest (shell--host-arguments))))
    (if (and worker-descriptor
             (equal arguments (list +prewarm-worker-argument+)))
        (progn
          (handler-case
              (prewarm-worker-lease worker-descriptor)
            (serious-condition (condition)
              (declare (ignore condition))
              (prewarm--hard-exit)))
          (setf ccl:*command-line-argument-list*
                (list (first ccl:*command-line-argument-list*))
                ccl:*unprocessed-command-line-arguments* nil)
          (with-terminal-control-signals
            (handler-case
                (main)
              (serious-condition (condition)
                (dispatch-report-error condition)
                (shell-quit 70)))))
        (with-terminal-control-signals
          (handler-case
              (progn
                (let ((executable
                        (or (shell--invocation-path)
                            (shell--executable-path))))
                  (when executable
                    (setenv "SHELL" executable)))
                (shell--process-arguments arguments)
                (main))
            (serious-condition (condition)
              (dispatch-report-error condition)
              (shell-quit 70)))))))

#+sbcl
(defun shell-toplevel ()
  "Run the SBCL source launcher with the normal cclsh argument protocol.
   With CCLSH_SERVER_MODE=run, serve sessions from this image instead (the
   saved image starts in a fraction of a second; loading the systems
   through ASDF took the first terminal of a login seconds)."
  (when (equal (getenv "CCLSH_SERVER_MODE") "run")
    (server-run (or (getenv "CCLSH_SERVER_SOCKET")
                    (error "Missing CCLSH_SERVER_SOCKET")))
    (shell-quit 0))
  (let ((arguments (rest (shell--host-arguments))))
    (with-terminal-control-signals
      (handler-case
          (progn
            (let ((executable
                    (or (shell--invocation-path)
                        (shell--executable-path))))
              (when executable
                (setenv "SHELL" executable)))
            (shell--process-arguments arguments)
            (main))
        (serious-condition (condition)
          (dispatch-report-error condition)
          (shell-quit 70))))))
