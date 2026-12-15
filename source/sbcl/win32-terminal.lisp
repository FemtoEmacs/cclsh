;;;; -- SBCL Windows console backend --
;;;
;;; Windows has no termios, process groups or job-control signals.  The
;;; console keeps a mode word per handle instead of termios, and a console
;;; delivers Ctrl-C to every process attached to it.  This file gives the
;;; Unix terminal interface of terminal.lisp the nearest console meaning:
;;;
;;;   - descriptors are Windows HANDLEs, as in SBCL's own Windows streams;
;;;   - raw mode is a console mode without line input and echo, with
;;;     virtual-terminal input and output, as Clinedi's Windows adapter sets;
;;;   - a terminal snapshot is the pair of console modes and code pages;
;;;   - the process "group" of a job is its first process id, and handing
;;;     the terminal to it only tells the Ctrl-C handler to leave the
;;;     interrupt to the child;
;;;   - stopping and continuing a job are not available.

(in-package #:cclsh)

;; HANDLE is pointer sized; SBCL's own Windows streams treat it as signed.
(sb-alien:define-alien-routine ("GetStdHandle" terminal--get-std-handle)
    (sb-alien:signed 64)
  (which (sb-alien:unsigned 32)))

(sb-alien:define-alien-routine ("GetConsoleMode" terminal--get-console-mode)
    sb-alien:int
  (handle (sb-alien:signed 64))
  (mode (* (sb-alien:unsigned 32))))

(sb-alien:define-alien-routine ("SetConsoleMode" terminal--set-console-mode)
    sb-alien:int
  (handle (sb-alien:signed 64))
  (mode (sb-alien:unsigned 32)))

(sb-alien:define-alien-routine ("GetConsoleCP" terminal--get-console-cp)
    (sb-alien:unsigned 32))

(sb-alien:define-alien-routine ("SetConsoleCP" terminal--set-console-cp)
    sb-alien:int
  (code-page (sb-alien:unsigned 32)))

(sb-alien:define-alien-routine ("GetConsoleOutputCP"
                                terminal--get-console-output-cp)
    (sb-alien:unsigned 32))

(sb-alien:define-alien-routine ("SetConsoleOutputCP"
                                terminal--set-console-output-cp)
    sb-alien:int
  (code-page (sb-alien:unsigned 32)))

(sb-alien:define-alien-routine ("GetLastError" terminal--get-last-error)
    (sb-alien:unsigned 32))

;;; Signal numbers keep their Linux values so that kill -l, exit statuses
;;; (128 + signal) and the job table read as they do on Unix.
(defconstant +sigcont+ 18)
(defconstant +sigtstp+ 20)
(defconstant +sigttin+ 21)
(defconstant +sigttou+ 22)
;; Errno values from the Windows C runtime's errno.h.
(defconstant +terminal-eintr+ 4)
(defconstant +terminal-esrch+ 3)
(defconstant +terminal-eperm+ 1)

(defconstant +terminal-std-input+ #xFFFFFFF6 "STD_INPUT_HANDLE.")
(defconstant +terminal-std-output+ #xFFFFFFF5 "STD_OUTPUT_HANDLE.")
(defconstant +terminal-std-error+ #xFFFFFFF4 "STD_ERROR_HANDLE.")

;; ENABLE_PROCESSED_INPUT, LINE_INPUT, ECHO_INPUT, WINDOW_INPUT,
;; MOUSE_INPUT and QUICK_EDIT_MODE are cleared in raw mode;
;; ENABLE_EXTENDED_FLAGS and VIRTUAL_TERMINAL_INPUT are set.
(defconstant +console-raw-input-cleared+ (logior #x1 #x2 #x4 #x8 #x10 #x40))
(defconstant +console-raw-input-set+ (logior #x80 #x200))
;; ENABLE_PROCESSED_OUTPUT and ENABLE_VIRTUAL_TERMINAL_PROCESSING.
(defconstant +console-output-set+ (logior #x1 #x4))
(defconstant +console-utf-8+ 65001)

(define-condition terminal-control-error (error)
  ((operation :initarg :operation :reader terminal-control-error-operation)
   (process-group :initarg :process-group
                  :reader terminal-control-error-process-group)
   (code :initarg :code :reader terminal-control-error-code))
  (:report
   (lambda (condition stream)
     (format stream "cannot ~a process group ~d: error ~d"
             (terminal-control-error-operation condition)
             (terminal-control-error-process-group condition)
             (terminal-control-error-code condition)))))

(define-condition terminal-attributes-error (error)
  ((operation :initarg :operation :reader terminal-attributes-error-operation)
   (code :initarg :code :reader terminal-attributes-error-code))
  (:report
   (lambda (condition stream)
     (format stream "cannot ~a console modes: error ~d"
             (terminal-attributes-error-operation condition)
             (terminal-attributes-error-code condition)))))

(defvar *terminal-control-signals-active* nil)
(defvar *terminal-saved-termios* nil
  "Console snapshot taken by TERMINAL-RAW, restored by TERMINAL-RESTORE.")
(defvar *terminal-shell-attributes* nil)
(defvar *terminal-foreground-group* nil
  "The job group that owns the console, or NIL while the shell owns it.")
(defvar *terminal-line-input-stream* nil
  "The console input stream used by the line editor, made on first use.")

;;; Wine's console does not implement all of the VT redraw controls used
;;; by the editor. Keep cooked console input there, rather than duplicating
;;; partial input down the screen. CCLSH_CONSOLE=basic also selects it on
;;; Windows; CCLSH_CONSOLE=vt explicitly requests the full line editor.
(sb-alien:define-alien-routine ("GetModuleHandleA" terminal--module-handle)
    (sb-alien:unsigned 64)
  (name sb-alien:c-string))
(sb-alien:define-alien-routine ("GetProcAddress" terminal--proc-address)
    (sb-alien:unsigned 64)
  (module (sb-alien:unsigned 64))
  (name sb-alien:c-string))

(defun terminal--basic-console-p ()
  "Use cooked line input when requested or running under Wine."
  (let ((choice (sb-ext:posix-getenv "CCLSH_CONSOLE")))
    (cond ((equal choice "basic") t)
          ((equal choice "vt") nil)
          (t (let ((module (terminal--module-handle "ntdll.dll")))
               (and (not (zerop module))
                    (not (zerop (terminal--proc-address
                                  module "wine_get_version")))))))))

;;; Standard handles

(defun terminal--std-handle (which)
  "Return the standard handle WHICH, or NIL when the process has none."
  (let ((handle (terminal--get-std-handle which)))
    (and (/= handle 0) (/= handle -1) handle)))

(defun terminal-standard-handles-setup ()
  "Make the shell descriptors this process's standard handles.
   Handles differ from one run to the next, so this runs at startup."
  (setf *shell-input-fd* (terminal--std-handle +terminal-std-input+)
        *shell-output-fd* (terminal--std-handle +terminal-std-output+)
        *shell-error-fd* (terminal--std-handle +terminal-std-error+)
        *terminal-line-input-stream* nil
        *terminal-foreground-group* nil)
  (values))

(terminal-standard-handles-setup)
(pushnew 'terminal-standard-handles-setup sb-ext:*init-hooks*)

(defun terminal--console-mode (handle)
  "Return HANDLE's console mode, or NIL when HANDLE is not a console."
  (and (integerp handle)
       (sb-alien:with-alien ((mode (sb-alien:unsigned 32)))
         (and (/= 0 (terminal--get-console-mode handle (sb-alien:addr mode)))
              mode))))

(defun terminal--errno ()
  "Return the calling thread's last Windows error."
  (terminal--get-last-error))

(defun terminal-tty-p ()
  "True when standard input is a console."
  (and (terminal--console-mode *shell-input-fd*) t))

(defun terminal-output-tty-p ()
  "True when presentation output is a console."
  (and *presentation-enabled* (not (terminal--basic-console-p))
       (terminal--console-mode *shell-output-fd*) t))

(defun terminal-line-input-stream ()
  "Return the stream the line editor reads keys from.
   SBCL's own console reader drops the carriage return that Enter sends in
   raw mode, so a console is read with Clinedi's ReadConsoleW stream."
  (if (and (terminal-tty-p) (not (terminal--basic-console-p)))
      (or *terminal-line-input-stream*
          (setf *terminal-line-input-stream*
                (make-instance 'clinedi::console-input-stream
                               :handle *shell-input-fd*)))
      *standard-input*))

;;; Semantic prompt markers

(defparameter *semantic-prompt-markers-enabled* t)
(defvar *semantic-command-marker-active* nil)

(defun terminal-semantic-marker (marker &optional (status 0))
  "Return Clinedi's OSC 133 sequence for MARKER and STATUS."
  (clinedi:semantic-prompt-marker-sequence marker :status status))

(defun terminal-write-semantic-marker
    (marker &optional (status 0) (stream *standard-output*)
             (enabled-p (and *semantic-prompt-markers-enabled*
                             (terminal-output-tty-p))))
  "Write one prompt lifecycle marker when terminal output permits it."
  (when enabled-p
    (write-string (terminal-semantic-marker marker status) stream)
    (force-output stream))
  (values))

(defun terminal-finish-semantic-command
    (&optional (status 0) (stream *standard-output*)
               (enabled-p (and *semantic-prompt-markers-enabled*
                               (terminal-output-tty-p))))
  "Emit the active command's completion marker once."
  (when *semantic-command-marker-active*
    (terminal-write-semantic-marker ':command-finished status stream enabled-p)
    (setf *semantic-command-marker-active* nil))
  (values))

;;; Console modes

(defun terminal-attributes ()
  "Return a snapshot of the console modes and code pages, or NIL."
  (let ((input (terminal--console-mode *shell-input-fd*)))
    (and input
         (list :input-mode input
               :output-mode (terminal--console-mode *shell-output-fd*)
               :input-code-page (terminal--get-console-cp)
               :output-code-page (terminal--get-console-output-cp)))))

(defun terminal--apply-snapshot (snapshot)
  "Apply SNAPSHOT. Return success and the Windows error."
  (let ((ok (/= 0 (terminal--set-console-mode
                   *shell-input-fd* (getf snapshot :input-mode)))))
    (when (getf snapshot :output-mode)
      (terminal--set-console-mode *shell-output-fd*
                                  (getf snapshot :output-mode)))
    (terminal--set-console-cp (getf snapshot :input-code-page))
    (terminal--set-console-output-cp (getf snapshot :output-code-page))
    (if ok (values t 0) (values nil (terminal--errno)))))

(defun terminal-raw ()
  "Switch the console to unbuffered, non-echoing virtual-terminal input."
  (when (terminal--basic-console-p)
    (return-from terminal-raw nil))
  (let ((snapshot (terminal-attributes)))
    (when snapshot
      (setf *terminal-saved-termios* snapshot)
      (unless (and
               (not (zerop (terminal--set-console-mode
                            *shell-input-fd*
                            (logior (logandc2 (getf snapshot :input-mode)
                                              +console-raw-input-cleared+)
                                    +console-raw-input-set+))))
               (getf snapshot :output-mode)
               (not (zerop (terminal--set-console-mode
                            *shell-output-fd*
                            (logior (getf snapshot :output-mode)
                                    +console-output-set+)))))
        (terminal--apply-snapshot snapshot)
        (setf *terminal-saved-termios* nil)
        (return-from terminal-raw nil))
      (terminal--set-console-cp +console-utf-8+)
      (terminal--set-console-output-cp +console-utf-8+)
      t)))

(defun terminal-restore ()
  "Restore the console state saved by TERMINAL-RAW."
  (when *terminal-saved-termios*
    (unwind-protect
        (multiple-value-bind (success code)
            (terminal--apply-snapshot *terminal-saved-termios*)
          (unless success
            (error 'terminal-attributes-error :operation "restore" :code code)))
      (setf *terminal-saved-termios* nil)))
  (values))

(defun terminal-attributes-checked ()
  "Return a console snapshot or signal TERMINAL-ATTRIBUTES-ERROR."
  (or (terminal-attributes)
      (error 'terminal-attributes-error :operation "read" :code (terminal--errno))))

(defun terminal-attributes-apply (attributes)
  "Apply ATTRIBUTES as obtained from TERMINAL-ATTRIBUTES."
  (when attributes
    (multiple-value-bind (success code) (terminal--apply-snapshot attributes)
      (unless success
        (error 'terminal-attributes-error :operation "apply" :code code))))
  (values))

(defun terminal-shell-attributes-save ()
  "Remember the console state at shell startup and enable escape sequences."
  (when (terminal--basic-console-p)
    (setf *presentation-enabled* nil))
  (when (terminal--console-mode *shell-output-fd*)
    (terminal--set-console-mode
     *shell-output-fd*
     (logior (terminal--console-mode *shell-output-fd*) +console-output-set+))
    (terminal--set-console-output-cp +console-utf-8+))
  (setf *terminal-shell-attributes* (terminal-attributes))
  (values))

(defun terminal-size ()
  "Return console rows and columns, defaulting to 24 by 80."
  (multiple-value-bind (rows columns)
      (clinedi::terminal-file-descriptor-size (or *shell-output-fd* 0))
    (values (or rows 24) (or columns 80))))

;;; Ctrl-C and the foreground job

(defun terminal--console-control (event)
  "Leave Ctrl-C and Ctrl-Break to a foreground child; else interrupt."
  (if (and *terminal-foreground-group* (member event '(0 1)))
      t
      (sb-win32::windows-console-control-handler event)))

(defun terminal-signals-setup ()
  "Install the console control handler that respects foreground jobs."
  (setf (sb-win32::console-control-handler) 'terminal--console-control)
  (values))

(defmacro with-terminal-control-signals (&body body)
  "Run BODY with CCLSH's console control policy."
  `(progn
     (terminal-signals-setup)
     (let ((*terminal-control-signals-active* t))
       ,@body)))

(defun terminal-own-process-group ()
  "Return the shell's group, which is its process id."
  (sb-posix:getpid))

(defun terminal-foreground (process-group)
  "Record that PROCESS-GROUP owns the console. Return success and errno."
  (setf *terminal-foreground-group*
        (and (integerp process-group)
             (/= process-group (terminal-own-process-group))
             process-group))
  (values t 0))

(defun terminal-current-foreground ()
  "Return the foreground group and errno."
  (values (or *terminal-foreground-group* (terminal-own-process-group)) 0))

(defun terminal-foreground-checked (process-group &key (operation "foreground"))
  "Make PROCESS-GROUP foreground or signal TERMINAL-CONTROL-ERROR."
  (multiple-value-bind (success code) (terminal-foreground process-group)
    (unless success
      (error 'terminal-control-error
             :operation operation :process-group process-group :code code)))
  (values))

(defun process-group-continue (process-group)
  "Windows processes cannot be stopped, so they need no continuing."
  (declare (ignore process-group))
  (values))

(defun process-group-stop (process-group)
  "Windows has no SIGTSTP; a running job keeps running."
  (declare (ignore process-group))
  (values))

;;; Output helpers

(defun terminal-colorize (text color &key bold)
  "Colorize TEXT only when output is a console."
  (if (terminal-output-tty-p) (ansi-colorize text color :bold bold) text))

(defun terminal-fresh-line ()
  "Ensure the next output begins on a new terminal line."
  (if (terminal-output-tty-p)
      (multiple-value-bind (rows columns) (terminal-size)
        (declare (ignore rows))
        (write-string (ansi-reverse-video "⏎"))
        (loop repeat (max 0 (- columns 2)) do (write-char #\space))
        (write-char #\return)
        (write-string (ansi-clear-line-right))
        (force-output))
      (fresh-line))
  (values))

(defun terminal-name ()
  "CONIN$ when this session reads a console, or NIL otherwise."
  (and (terminal-tty-p) "CONIN$"))

;;; The shared session server needs Unix sockets and descriptor passing.

(defun server-run (path)
  "Report that the session server is not available on Windows."
  (declare (ignore path))
  (format *error-output* "cclsh: the session server is not available on Windows~%")
  (quit 70))
