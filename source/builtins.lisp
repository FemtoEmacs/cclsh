;;;; -- Builtin commands --
;;;
;;; Commands implemented in Lisp. Each DEFCOMMAND is callable from the
;;; command line by name and from Lisp forms as an ordinary function.

(in-package #:cclsh)

(defun builtins--exit-code (status)
  "The exit code STATUS denotes, or NIL when it is not an integer.
   Strings must be a whole decimal integer; codes wrap modulo 256 as
   the operating system reports them."
  (let ((value (cond ((integerp status)
                      status)
                     (t
                      (let ((text (string-trim *whitespace-characters*
                                               (princ-to-string status))))
                        (multiple-value-bind (number end)
                            (parse-integer text :junk-allowed t)
                          (and number
                               (plusp (length text))
                               (= end (length text))
                               number)))))))
    (and value (mod value 256))))

(defcommand exit (&optional status)
  "Exit the shell. STATUS defaults to the last command's status. With
   stopped jobs the first exit only warns; exit again to leave anyway.
   A STATUS that is not an integer is refused and the shell keeps going."
  (let ((code (if (null status)
                  *last-status*
                  (builtins--exit-code status))))
    (cond ((null code)
           (format *error-output* "~a~%"
                   (ansi-colorize
                    (format nil "exit: numeric argument required: ~a" status)
                    ':red))
           (force-output *error-output*)
           2)
          ((jobs-exit-blocked-p)
           1)
          (t
           (terminal-restore)
           (shell-quit code)))))

(defcommand rehash ()
  "Forget cached PATH lookups and completion candidates."
  (clrhash *path-cache*)
  (setf *path-cache-source* nil)
  (setf *path-command-names* nil)
  (setf *path-command-names-source* nil)
  0)

(defcommand commands ()
  "List the shell commands defined in Lisp."
  (let ((found nil))
    (do-symbols (symbol *package*)
      (when (and (boundp symbol)
                 (typep (symbol-value symbol) 'command))
        (pushnew (cons (string-downcase (symbol-name symbol))
                       (symbol-value symbol))
                 found :key #'car :test #'string=)))
    (dolist (pair (command-registered-names))
      (pushnew pair found :key #'car :test #'string=))
    (let* ((sorted (sort found #'string< :key #'car))
           (width  (loop for pair in sorted
                         maximize (length (car pair)))))
      (dolist (pair sorted)
        (let* ((documentation (command-documentation (cdr pair)))
               (name          (format nil "~va" width (car pair))))
          (format t "~a  ~a~%"
                  (terminal-colorize name ':cyan)
                  (if documentation
                      (subseq documentation 0
                              (position #\newline documentation))
                      ""))))))
  0)


;;; Environment

(defcommand export (&rest assignments)
  "Set environment variables: export NAME=value... A bare NAME prints
   its current value; no arguments print the whole environment."
  (if (null assignments)
      (dolist (entry (environment-variables))
        (format t "~a~%" entry))
      (dolist (assignment assignments)
        (let ((split (position #\= assignment)))
          (if split
              (setenv (subseq assignment 0 split)
                      (subseq assignment (1+ split)))
              (let ((value (getenv assignment)))
                (if value
                    (format t "~a=~a~%" assignment value)
                    (format *error-output* "export: ~a is unset~%"
                            assignment)))))))
  0)

(defcommand unset (&rest names)
  "Remove environment variables. Names are symbols or strings."
  (dolist (name names)
    (unsetenv name))
  0)


;;; Quicklisp

(defvar *packaged-quicklisp-template* nil
  "Read-only Quicklisp template included by a binary package, or NIL.")

(defvar *packaged-quicklisp-files* nil
  "Sanitized Quicklisp template files embedded in a saved image, or NIL.")

(defvar *packaged-quicklisp-home* nil
  "Writable Quicklisp home selected for this packaged process, or NIL.")

(defvar *packaged-quicklisp-user-setup-home* nil
  "Quicklisp home whose local-init files ran in this process, or NIL.")

(defvar *packaged-quicklisp-last-error* nil
  "Last packaged Quicklisp initialization error already reported.")

(defun quicklisp--directory-pathname (path)
  "Return PATH as an absolute or relative directory pathname."
  (uiop:ensure-directory-pathname (pathname path)))

(defun quicklisp--personal-home ()
  "Return an existing personal Quicklisp home, or NIL."
  (let ((home (merge-pathnames
               "quicklisp/"
               (quicklisp--directory-pathname (home-directory)))))
    (when (probe-file (merge-pathnames "setup.lisp" home))
      home)))

(defun quicklisp--packaged-home ()
  "Return the writable Quicklisp home used by a packaged image."
  (let* ((xdg  (getenv "XDG_DATA_HOME"))
         (base (if (and xdg (plusp (length xdg)))
                   (quicklisp--directory-pathname xdg)
                   (merge-pathnames ".local/share/"
                                    (quicklisp--directory-pathname
                                     (home-directory))))))
    (merge-pathnames "cclsh/quicklisp/" base)))

(defun quicklisp--copy-directory-tree (source target)
  "Copy the regular files and directories below SOURCE into TARGET."
  (ensure-directories-exist target)
  (dolist (file (uiop:directory-files source))
    (uiop:copy-file file (merge-pathnames (file-namestring file) target)))
  (dolist (directory (uiop:subdirectories source))
    (quicklisp--copy-directory-tree
     directory
     (merge-pathnames (enough-namestring directory source) target)))
  target)

(defun quicklisp--copy-embedded-files (files target)
  "Copy embedded Quicklisp FILES below TARGET."
  (dolist (entry files)
    (let* ((relative (first entry))
           (contents (second entry))
           (target-file (merge-pathnames relative target)))
      (unless (and (stringp relative)
                   (uiop:relative-pathname-p (pathname relative))
                   (uiop:subpathp target-file target))
        (error "Unsafe embedded Quicklisp path: ~s" relative))
      (ensure-directories-exist target-file)
      (with-open-file (stream target-file
                              :direction ':output
                              :element-type '(unsigned-byte 8)
                              :if-exists ':error
                              :if-does-not-exist ':create)
        (write-sequence contents stream))))
  target)

(defun quicklisp--copy-packaged-template (target)
  "Copy the packaged Quicklisp template below TARGET."
  (prog1
      (cond (*packaged-quicklisp-template*
             (quicklisp--copy-directory-tree
              (quicklisp--directory-pathname *packaged-quicklisp-template*)
              target))
            (*packaged-quicklisp-files*
             (quicklisp--copy-embedded-files
              *packaged-quicklisp-files* target))
            (t
             (error "Saved image contains no packaged Quicklisp template")))
    (ensure-directories-exist
     (merge-pathnames "local-projects/system-index.txt" target))))

(defun quicklisp--install-packaged-home (target)
  "Atomically initialize TARGET from the packaged Quicklisp template."
  (when (probe-file (merge-pathnames "setup.lisp" target))
    (return-from quicklisp--install-packaged-home target))
  (when (probe-file target)
    (error "Quicklisp home exists without setup.lisp: ~a" target))
  (let* ((parent (uiop:pathname-parent-directory-pathname target))
         (temporary
           (merge-pathnames
            (format nil ".quicklisp.~d.tmp/" (ccl::getpid))
            parent)))
    (ensure-directories-exist parent)
    (when (probe-file temporary)
      (uiop:delete-directory-tree temporary
                                  :validate t
                                  :if-does-not-exist ':ignore))
    (unwind-protect
        (progn
          (quicklisp--copy-packaged-template temporary)
          (handler-case
              (rename-file temporary target)
            (file-error (condition)
              (unless (probe-file (merge-pathnames "setup.lisp" target))
                (error condition))))
          target)
      (when (probe-file temporary)
        (uiop:delete-directory-tree temporary
                                    :validate t
                                    :if-does-not-exist ':ignore)))))

(defun quicklisp--rebase (home)
  "Point the loaded Quicklisp client at writable HOME."
  (let ((quicklisp-home
          (find-symbol "*QUICKLISP-HOME*" '#:ql-setup))
        (local-directories
          (find-symbol "*LOCAL-PROJECT-DIRECTORIES*"
                       '#:quicklisp-client)))
    (unless (and quicklisp-home local-directories)
      (return-from quicklisp--rebase nil))
    (let ((directories (list (merge-pathnames "local-projects/" home))))
      (when *packaged-quicklisp-template*
        (pushnew
         (uiop:pathname-parent-directory-pathname
          (quicklisp--directory-pathname *packaged-quicklisp-template*))
         directories
         :test #'equal))
      (setf (symbol-value quicklisp-home) home
            (symbol-value local-directories) (nreverse directories)))
    (setf asdf:*central-registry*
          (list (merge-pathnames "quicklisp/" home)))
    (setf asdf:*user-cache*
          (uiop:xdg-cache-home "common-lisp" ':implementation))
    (asdf:initialize-output-translations nil)
    ;; The default ASDF registry recursively searches ~/common-lisp. Leave
    ;; that work until the first system lookup instead of delaying every
    ;; shell startup.
    (setf asdf:*source-registry-parameter* nil)
    (asdf:clear-source-registry)
    t))

(defun quicklisp--select-packaged-home ()
  "Select or initialize the writable packaged Quicklisp home."
  (let ((override (getenv "CCLSH_QUICKLISP_HOME")))
    (cond ((and override (plusp (length override)))
           (quicklisp--install-packaged-home
            (quicklisp--directory-pathname override)))
          ((quicklisp--personal-home))
          (t
           (quicklisp--install-packaged-home
            (quicklisp--packaged-home))))))

(defun quicklisp--packaged-p ()
  "Return true when this image contains a packaged Quicklisp template."
  (or *packaged-quicklisp-template* *packaged-quicklisp-files*))

(defun quicklisp--report-packaged-error (condition)
  "Report packaged Quicklisp CONDITION once and return NIL."
  (let ((message (princ-to-string condition)))
    (unless (string= message (or *packaged-quicklisp-last-error* ""))
      (format *error-output*
              "cclsh: packaged Quicklisp unavailable: ~a~%"
              message))
    (setf *packaged-quicklisp-last-error* message))
  nil)

(defun quicklisp-packaged-setup ()
  "Prepare writable Quicklisp state for a binary package."
  (when (and (quicklisp--packaged-p)
             (find-package '#:quicklisp))
    (when *packaged-quicklisp-home*
      (return-from quicklisp-packaged-setup t))
    (handler-case
        (let ((home (quicklisp--select-packaged-home)))
          (unless (quicklisp--rebase home)
            (error "loaded Quicklisp cannot be rebased"))
          (setf *packaged-quicklisp-home* home
                *packaged-quicklisp-last-error* nil)
          t)
      (error (condition)
        (quicklisp--report-packaged-error condition)))))

(defun quicklisp-packaged-user-setup ()
  "Load personal Quicklisp local-init files for a configured session."
  (when (quicklisp-packaged-setup)
    (when (equal *packaged-quicklisp-home*
                 *packaged-quicklisp-user-setup-home*)
      (return-from quicklisp-packaged-user-setup t))
    (handler-case
        (let ((setup (find-symbol "SETUP" '#:quicklisp-client)))
          (unless (and setup (fboundp setup))
            (error "loaded Quicklisp has no setup function"))
          (funcall setup)
          (setf *packaged-quicklisp-user-setup-home*
                *packaged-quicklisp-home*)
          t)
      (error (condition)
        (format *error-output*
                "cclsh: Quicklisp local setup failed: ~a~%"
                condition)
        nil))))

(defun quicklisp-setup ()
  "Make Quicklisp available in the running shell. Loads an existing
   ~/quicklisp/setup.lisp, or downloads and installs Quicklisp with
  curl on first use. Returns true when Quicklisp is available."
  (let ((setup
          (merge-pathnames
           "quicklisp/setup.lisp"
           (quicklisp--directory-pathname (home-directory)))))
    (cond ((find-package '#:quicklisp)
           (if (quicklisp--packaged-p)
               (quicklisp-packaged-user-setup)
               t))
          ((probe-file setup)
           (load setup :verbose nil :external-format ':utf-8)
           t)
          (t
           (let ((bootstrap (concatenate 'string (config-directory)
                                         "quicklisp-bootstrap.lisp")))
             (ensure-directories-exist (config-directory))
             (when (zerop (run "curl" "-fsSL" "-o" bootstrap
                               "https://beta.quicklisp.org/quicklisp.lisp"))
               (load bootstrap :verbose nil :external-format ':utf-8)
               (funcall (find-symbol "INSTALL" '#:quicklisp-quickstart))
               t))))))

;;; Terminal application controls. OSC titles carry a reserved, exact command;
;;; the graphical frontends consume it instead of displaying it as a title.
(defvar *terminal-tab-serial* 0)

(defun terminal-windows-tab-arguments (executable directory &optional (action "tab"))
  "Arguments for the Windows Terminal action, preserving path boundaries."
  (cond ((string= action "tab")
         (list "-w" "0" "new-tab" "--title" "CCLSH"
               "--startingDirectory" directory executable))
        ((string= action "ntab") (list "-w" "0" "focus-tab" "--next"))
        ((string= action "ptab") (list "-w" "0" "focus-tab" "--previous"))
        (t (error "Unknown Windows Terminal action: ~a" action))))

#+win32
(defun terminal-windows-tab-action (action)
  "Control Windows Terminal tabs; closing a tab exits its shell."
  (when (string= action "xtab")
    (shell-quit 0))
  (let ((program (path-search "wt.exe" :refresh t)))
    (unless program
      (error "Tab commands require Windows Terminal (wt.exe) on PATH."))
    (let* ((arguments (terminal-windows-tab-arguments
                       (uiop:native-namestring sb-ext:*runtime-pathname*)
                       (uiop:native-namestring (current-directory)) action))
           (child (ccl:run-program program arguments :wait t
                                   :output *standard-output*
                                   :error *error-output*)))
      (unless (eql 0 (sb-ext:process-exit-code child))
        (error "Windows Terminal could not perform ~a." action))))
  (values))

(defun terminal-tab-action (action)
  #+win32
  (unless (equal (getenv "TERM_PROGRAM") "CCLSH")
    (return-from terminal-tab-action (terminal-windows-tab-action action)))
  (unless (equal (getenv "TERM_PROGRAM") "CCLSH")
    (error "Tab commands require the CCLSH terminal application."))
  (format t "~c]2;CCLSH:~a:~d~c" #\Escape action (incf *terminal-tab-serial*) (code-char 7))
  (finish-output)
  (values))

(defcommand screen-reader (&optional (state "on"))
  "Screen-reader mode of the CCLSH app on macOS: on or off (on).
   On, VoiceOver can read the terminal, and macOS gives its audio
   feedback, such as a beep when an arrow key can move no further."
  (let ((on (cond ((member state '(t "on" "t") :test #'equalp) t)
                  ((member state '(nil "off" "nil") :test #'equalp) nil)
                  (t (error "screen-reader takes on or off, not ~a" state)))))
    (unless (equal (getenv "TERM_PROGRAM") "CCLSH")
      (error "screen-reader: only the CCLSH terminal application has ~
              a screen-reader mode."))
    (format t "~c]2;CCLSH:screen-reader-~a:~d~c" #\Escape (if on "on" "off")
            (incf *terminal-tab-serial*) (code-char 7))
    (finish-output)
    (values)))

(defcommand tab ()
  "Open a new terminal tab (Cmd-T on macOS)."
  (terminal-tab-action "tab"))
(defcommand xtab ()
  "Close this terminal tab (Cmd-W on macOS)."
  (terminal-tab-action "xtab"))
(defcommand ntab ()
  "Select the next terminal tab."
  (terminal-tab-action "ntab"))
(defcommand ptab ()
  "Select the previous terminal tab."
  (terminal-tab-action "ptab"))


;;; Command inspection, history and file mode mask

(defun builtins--report-error (control &rest arguments)
  "Print a red diagnostic built from CONTROL and ARGUMENTS."
  (format *error-output* "~a~%"
          (ansi-colorize (apply #'format nil control arguments) ':red))
  (force-output *error-output*)
  (values))

(defcommand shell-type (&rest names)
  "Tell how each NAME would run as a command: a shell builtin, the
   program file found in PATH, or a Lisp function to call as (NAME).
   Returns 1 when some NAME is none of these."
  (let ((status 0))
    (dolist (name (mapcar #'princ-to-string names) status)
      (multiple-value-bind (kind target)
          (command-resolve name)
        (case kind
          (:builtin
           (format t "~a is a shell builtin~%" name))
          (:external
           (format t "~a is ~a~%" name target))
          (t
           (let ((symbol (and (notany #'whitespace-char-p name)
                              (find-symbol (string-upcase name) *package*))))
             (cond ((and symbol (macro-function symbol))
                    (format t "~a is a Lisp macro~%" name))
                   ((and symbol (fboundp symbol))
                    (format t "~a is a Lisp function~%" name))
                   (t
                    (builtins--report-error "type: ~a: not found" name)
                    (setf status 1))))))))))

(command-register-name "type" 'shell-type)

(defcommand shell-history (&optional count)
  "Print the command history with entry numbers, oldest first. With
   COUNT, print only the last COUNT entries."
  (let* ((total (length *history*))
         (limit (cond ((null count) total)
                      (t (let ((number (ignore-errors
                                        (parse-integer
                                         (princ-to-string count)))))
                           (if (and number (>= number 0))
                               (min number total)
                               nil))))))
    (cond ((null limit)
           (builtins--report-error
            "history: COUNT must be a non-negative integer: ~a" count)
           2)
          (t
           (loop for index from (- total limit) below total
                 do (format t "~5d  ~a~%" (1+ index) (aref *history* index)))
           0))))

(command-register-name "history" 'shell-history)

(defun builtins--umask (mask)
  "Set the process file mode creation mask to MASK and return the old one."
  #+sbcl (sb-posix:umask mask)
  #-sbcl (external-call "umask" :unsigned-fullword mask :unsigned-fullword))

(defun builtins--parse-umask (text)
  "The mask the octal string TEXT denotes, or NIL."
  (and (plusp (length text))
       (<= (length text) 4)
       (every (lambda (char) (digit-char-p char 8)) text)
       (parse-integer text :radix 8)))

(defcommand shell-umask (&optional mode)
  "Print the file mode creation mask in octal, or set it from the octal
   MODE, such as 022 or 077. New files and child programs use it."
  (cond (*session-process-function*
         (builtins--report-error
          "umask: not available in shared terminal sessions")
         1)
        ((null mode)
         (let ((mask (builtins--umask #o022)))
           (builtins--umask mask)
           (format t "~4,'0o~%" mask)
           0))
        (t
         (let ((mask (builtins--parse-umask (princ-to-string mode))))
           (cond ((null mask)
                  (builtins--report-error
                   "umask: octal mode required: ~a" mode)
                  2)
                 (t
                  (builtins--umask mask)
                  0))))))

(command-register-name "umask" 'shell-umask)
