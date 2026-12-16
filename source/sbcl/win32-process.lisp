;;;; -- SBCL Windows process backend --
;;;
;;; The Unix backend spawns with POSIX_SPAWN and reaps with WAITPID.  On
;;; Windows a descriptor is a HANDLE, a child is started by CreateProcess
;;; through SB-EXT:RUN-PROGRAM, and a monitor thread waits on the child's
;;; process handle.  Windows has no signals: SIGKILL, SIGTERM, SIGINT and
;;; the other terminating signals end the child with TerminateProcess,
;;; while the stop and continue signals do nothing.
;;;
;;; CreateProcess passes standard handles only when they are inheritable,
;;; and then every inheritable handle of the shell goes to the child.  The
;;; shell's own handles therefore stay private; each spawn makes
;;; inheritable copies of the three it passes, under one lock, and closes
;;; them as soon as the child exists.  That keeps a pipe's writer out of
;;; unrelated children, so its reader still sees end of file.

(in-package #:cclsh)

(sb-alien:define-alien-routine ("GetCurrentProcess" process--current-process)
    (sb-alien:signed 64))

(sb-alien:define-alien-routine ("DuplicateHandle" process--duplicate-handle)
    sb-alien:int
  (source-process (sb-alien:signed 64))
  (source (sb-alien:signed 64))
  (target-process (sb-alien:signed 64))
  (target (* (sb-alien:signed 64)))
  (access (sb-alien:unsigned 32))
  (inherit sb-alien:int)
  (options (sb-alien:unsigned 32)))

(sb-alien:define-alien-routine ("CloseHandle" process--close-handle)
    sb-alien:int
  (handle (sb-alien:signed 64)))

(sb-alien:define-alien-routine ("CreatePipe" process--create-pipe)
    sb-alien:int
  (read (* (sb-alien:signed 64)))
  (write (* (sb-alien:signed 64)))
  (attributes (* t))
  (size (sb-alien:unsigned 32)))

(sb-alien:define-alien-routine ("OpenProcess" process--open-process)
    (sb-alien:signed 64)
  (access (sb-alien:unsigned 32))
  (inherit sb-alien:int)
  (pid (sb-alien:unsigned 32)))

(sb-alien:define-alien-routine ("TerminateProcess" process--terminate-process)
    sb-alien:int
  (handle (sb-alien:signed 64))
  (code (sb-alien:unsigned 32)))

(sb-alien:define-alien-routine ("GetLastError" process--last-error)
    (sb-alien:unsigned 32))

(defconstant +process-duplicate-same-access+ 2)
(defconstant +process-terminate-access+ 1 "PROCESS_TERMINATE.")
;; NTSTATUS STATUS_CONTROL_C_EXIT: how a console child reports Ctrl-C.
(defconstant +process-control-c-exit+ #xC000013A)

(defconstant +process-o-read-only+ sb-unix:o_rdonly)
(defconstant +process-o-write-only+ sb-unix:o_wronly)
(defconstant +process-o-create+ sb-unix:o_creat)
(defconstant +process-o-truncate+ sb-unix:o_trunc)
(defconstant +process-o-append+ sb-unix:o_append)
;; Linux signal numbers, so statuses read 128 + signal as on Unix.
(defconstant +process-sigkill+ 9)
(defconstant +process-sigint+ 2)
(defconstant +process-sigquit+ 3)
(defconstant +process-sigpipe+ 13)
(defconstant +process-sigtstp+ 20)
(defconstant +process-sigttin+ 21)
(defconstant +process-sigttou+ 22)
;; Errno values from the Windows C runtime's errno.h.
(defconstant +process-eintr+ 4)
(defconstant +process-echild+ 10)
(defconstant +process-esrch+ 3)
(defconstant +process-enoexec+ 8)
(defconstant +process-enoent+ 2)

(defparameter *process-inert-signals* '(0 17 18 19 20 21 22)
  "Signal numbers that cannot act on a Windows process: the existence
   probe, SIGCHLD and the stop and continue signals.")

(define-condition process-spawn-error (error)
  ((program :initarg :program :reader process-spawn-error-program)
   (operation :initarg :operation :reader process-spawn-error-operation)
   (code :initarg :code :reader process-spawn-error-code)
   (detail :initarg :detail :initform nil
           :reader process-spawn-error-detail))
  (:report
   (lambda (condition stream)
     (format stream "Cannot ~a ~a: ~a"
             (process-spawn-error-operation condition)
             (process-spawn-error-program condition)
             (or (process-spawn-error-detail condition)
                 (process--error-string
                  (process-spawn-error-code condition)))))))

(defstruct (shell-process (:constructor process--make (pid &key event)))
  "A child owned and reaped by CCLSH."
  (pid 0 :type integer :read-only t)
  (state ':running)
  (code nil)
  (generation 0)
  (event nil)
  (monitor nil)
  (session nil)
  (group 0)
  (object nil)
  (kill-signal nil)
  (lock (ccl:make-lock "cclsh child state") :read-only t))

(defvar *process-table-lock* (ccl:make-lock "cclsh child table"))
(defvar *process-table* '()
  "Live children, so that a group or a pid can be signaled.")
(defvar *process-spawn-lock* (ccl:make-lock "cclsh spawn")
  "Serializes the window in which spawn handles are inheritable.")

(defun process--error-string (code)
  "Return a description of errno CODE."
  (let ((text (ignore-errors (sb-int:strerror code))))
    (if (and (stringp text) (plusp (length text)))
        text
        (format nil "error ~d" code))))

(defun process--windows-error (program operation)
  "Signal a process error for the calling thread's last Windows error."
  (error 'process-spawn-error :program program :operation operation
         :code (process--last-error)
         :detail (format nil "Windows error ~d" (process--last-error))))

;;; Descriptors

(defun fd-close (descriptor)
  "Close DESCRIPTOR, ignoring an absent or already-closed handle."
  (when (integerp descriptor)
    (ignore-errors (sb-unix:unix-close descriptor)))
  (values))

(defun process--duplicate (descriptor inherit)
  "Return a copy of DESCRIPTOR, inheritable when INHERIT is true."
  (sb-alien:with-alien ((copy (sb-alien:signed 64)))
    (if (zerop (process--duplicate-handle
                (process--current-process) descriptor
                (process--current-process) (sb-alien:addr copy)
                0 (if inherit 1 0) +process-duplicate-same-access+))
        (process--windows-error descriptor "duplicate handle")
        copy)))

(defun fd-duplicate (descriptor &optional (minimum 3))
  "Duplicate DESCRIPTOR as a private, non-inheritable handle."
  (declare (ignore minimum))
  (process--duplicate descriptor nil))

(defun fd-cloexec-pipe ()
  "Create a pipe whose handles no child inherits."
  (sb-alien:with-alien ((read (sb-alien:signed 64))
                        (write (sb-alien:signed 64)))
    (when (zerop (process--create-pipe (sb-alien:addr read)
                                       (sb-alien:addr write) nil 0))
      (process--windows-error "pipe" "create"))
    (values read write)))

(defun process--native-path (path)
  "Return PATH as a Windows file name; /dev/null is the NUL device."
  (let ((text (if (pathnamep path)
                  (sb-ext:native-namestring (merge-pathnames path))
                  path)))
    (if (string= text "/dev/null") "NUL" text)))

(defun process--open (path flags)
  "Open PATH with Unix-style FLAGS and return its handle."
  (multiple-value-bind (handle code)
      (sb-unix:unix-open (process--native-path path) flags #o666)
    (or handle
        (error 'process-spawn-error :program path :operation "open"
               :code +process-enoent+
               :detail (format nil "Windows error ~d" code)))))

(defun fd-open-input (path)
  "Open PATH for byte input."
  (process--open path +process-o-read-only+))

(defun fd-open-output (path &key append (mode #o666))
  "Open PATH for output, preserving APPEND semantics."
  (declare (ignore mode))
  (process--open path (logior +process-o-write-only+ +process-o-create+
                              (if append +process-o-append+
                                  +process-o-truncate+))))

(defun fd-set-mode (descriptor mode)
  "Windows files have no Unix permission bits to set."
  (declare (ignore descriptor mode))
  (values))

(defun path-set-mode (path mode)
  "Set PATH's read-only state from MODE's owner write bit."
  (handler-case
      (sb-posix:chmod (namestring (merge-pathnames path)) mode)
    (sb-posix:syscall-error (condition)
      (error 'process-spawn-error :program path
             :operation "set permissions"
             :code (sb-posix:syscall-errno condition))))
  (values))

(defun fd-input-stream (descriptor &key (auto-close t))
  "Make a UTF-8 character input stream for DESCRIPTOR."
  (sb-sys:make-fd-stream descriptor :input t :output nil
                         :element-type 'character :external-format :utf-8
                         :auto-close auto-close))

(defun fd-output-stream (descriptor &key (auto-close t))
  "Make a UTF-8 character output stream for DESCRIPTOR."
  (sb-sys:make-fd-stream descriptor :input nil :output t
                         :element-type 'character :external-format :utf-8
                         :auto-close auto-close))

;;; Spawning

(defun process--inheritable-stream (descriptor direction)
  "Return an inheritable copy of DESCRIPTOR wrapped in a stream, or NIL."
  (and (integerp descriptor)
       (let ((copy (process--duplicate descriptor t)))
         (sb-sys:make-fd-stream copy
                                :input (eq direction :input)
                                :output (eq direction :output)
                                :element-type '(unsigned-byte 8)
                                :auto-close nil))))

(defun process--run (program arguments environment fd0 fd1 fd2)
  "Start PROGRAM with handles FD0, FD1 and FD2 and return SBCL's process."
  (ccl:with-lock-grabbed (*process-spawn-lock*)
    (let ((streams '()))
      (unwind-protect
          (flet ((pass (descriptor direction)
                   (let ((stream (process--inheritable-stream
                                  descriptor direction)))
                     (when stream (push stream streams))
                     stream)))
            (let ((input (pass fd0 :input))
                  (output (pass fd1 :output))
                  (diagnostics (pass fd2 :output)))
              (let ((object
                      (handler-case
                          (sb-ext:run-program
                           (sb-ext:parse-native-namestring program)
                           (mapcar #'ccl::windows-utf16-code-units arguments)
                           :search t :wait nil
                           :environment environment
                           :directory (current-directory)
                           :input input :output output
                           :error diagnostics)
                        (error (condition)
                          (error 'process-spawn-error
                                 :program program :operation "spawn"
                                 :code +process-enoent+
                                 :detail (princ-to-string condition))))))
                ;; RUN-PROGRAM records the streams it was given, and
                ;; PROCESS-CLOSE would close them again; they are this
                ;; function's to close, now that the child has its copies.
                (setf (sb-ext:process-input object) nil
                      (sb-ext:process-output object) nil
                      (sb-ext:process-error object) nil)
                object)))
        (dolist (stream streams)
          (fd-close (sb-sys:fd-stream-fd stream)))))))

(defun shell-process-spawn (program arguments
                            &key (process-group 0) (fd0 *shell-input-fd*)
                              (fd1 *shell-output-fd*) (fd2 *shell-error-fd*)
                              (environment (environment-variables))
                              event close-fds)
  "Spawn PROGRAM with ARGUMENTS and return an unmonitored child record.
   A PROCESS-GROUP of zero makes the child the leader of its own group."
  (declare (ignore close-fds))
  (let* ((object (process--run (namestring program)
                               (mapcar #'string arguments)
                               (mapcar #'string environment)
                               fd0 fd1 fd2))
         (process (process--make (sb-ext:process-pid object) :event event)))
    (setf (shell-process-object process) object
          (shell-process-group process)
          (if (and (integerp process-group) (plusp process-group))
              process-group
              (shell-process-pid process)))
    (ccl:with-lock-grabbed (*process-table-lock*)
      (push process *process-table*))
    process))

;;; Child state

(defun process--publish-state (process state code)
  "Publish one child transition and notify its event semaphore."
  (let (event)
    (ccl:with-lock-grabbed ((shell-process-lock process))
      (setf (shell-process-state process) state
            (shell-process-code process) code)
      (incf (shell-process-generation process))
      (setf event (shell-process-event process)))
    (when event (ccl:signal-semaphore event)))
  (values))

(defun shell-process-note-continued (process generation)
  "Windows children never stop, so there is nothing to continue."
  (declare (ignore process generation))
  (values))

(defun process--finish (process)
  "Publish PROCESS's final state after its handle has been signaled."
  (let* ((object (shell-process-object process))
         (code (or (ignore-errors (sb-ext:process-exit-code object)) 127))
         (killed (shell-process-kill-signal process)))
    (ignore-errors (sb-ext:process-close object))
    (ccl:with-lock-grabbed (*process-table-lock*)
      (setf *process-table* (delete process *process-table*)))
    (cond (killed
           (process--publish-state process ':signaled killed))
          ((= code +process-control-c-exit+)
           (process--publish-state process ':signaled +process-sigint+))
          (t
           (process--publish-state process ':exited (logand code #xff))))))

(defun process--wait (process)
  "Monitor PROCESS until it exits."
  (handler-case
      (sb-ext:process-wait (shell-process-object process))
    (error ()))
  (process--finish process)
  (values))

(defun shell-process-start-monitor (process &optional event)
  "Start PROCESS's monitor thread once and return PROCESS."
  (ccl:with-lock-grabbed ((shell-process-lock process))
    (when event (setf (shell-process-event process) event))
    (unless (shell-process-monitor process)
      (setf (shell-process-monitor process)
            (ccl:process-run-function
             (format nil "cclsh child ~d" (shell-process-pid process))
             #'process--wait process))))
  process)

(defun shell-process-snapshot (process)
  "Return PROCESS's state, code and transition generation atomically."
  (ccl:with-lock-grabbed ((shell-process-lock process))
    (values (shell-process-state process) (shell-process-code process)
            (shell-process-generation process))))

(defun shell-process-status (process)
  "Return PROCESS's state, code and transition generation."
  (shell-process-snapshot process))

(defun shell-process-live-state (process)
  "Return :RUNNING or :DONE for PROCESS."
  (case (nth-value 0 (shell-process-snapshot process))
    (:stopped ':stopped)
    ((:exited :signaled) ':done)
    (t ':running)))

(defun shell-process-exit-status (process)
  "Return PROCESS's shell status, or NIL while it remains live."
  (multiple-value-bind (state code) (shell-process-snapshot process)
    (case state
      (:exited code)
      (:signaled (+ 128 code))
      (t nil))))

;;; Signals

(defun process--terminate (process signal)
  "End PROCESS for SIGNAL unless SIGNAL cannot act on Windows."
  (unless (member signal *process-inert-signals*)
    (unless (shell-process-kill-signal process)
      (setf (shell-process-kill-signal process) signal))
    (ignore-errors (sb-ext:process-kill (shell-process-object process) signal)))
  t)

(defun process--members (target)
  "Return live children of group TARGET, or of pid -TARGET when negative."
  (ccl:with-lock-grabbed (*process-table-lock*)
    (remove-if-not (lambda (process)
                     (if (minusp target)
                         (= (shell-process-pid process) (- target))
                         (= (shell-process-group process) target)))
                   *process-table*)))

(defun process--terminate-foreign (pid signal)
  "End a process this shell did not start. Return success and errno."
  (if (member signal *process-inert-signals*)
      (values t 0)
      (let ((handle (process--open-process +process-terminate-access+ 0 pid)))
        (if (zerop handle)
            (values nil +process-esrch+)
            (unwind-protect
                (if (zerop (process--terminate-process handle (+ 128 signal)))
                    (values nil +process-esrch+)
                    (values t 0))
              (process--close-handle handle))))))

(defun shell-process-kill (process signal &key group)
  "Send SIGNAL to PROCESS or to its group."
  (if group
      (process-group-kill (shell-process-group process) signal)
      (process--terminate process signal)))

(defun process-group-kill (process-group signal)
  "Send SIGNAL to PROCESS-GROUP, or to pid -PROCESS-GROUP when negative.
   Return success and errno."
  (let ((members (process--members process-group)))
    (cond (members
           (dolist (process members) (process--terminate process signal))
           (values t 0))
          ((minusp process-group)
           (process--terminate-foreign (- process-group) signal))
          (t
           (values nil +process-esrch+)))))

(defun shell-process-kill-reap (process &optional (signal +process-sigkill+))
  "Ensure PROCESS is terminated and reaped, returning its shell status."
  (unless (eq (shell-process-live-state process) ':done)
    (process--terminate process signal))
  (let ((monitor (ccl:with-lock-grabbed ((shell-process-lock process))
                   (shell-process-monitor process))))
    (if monitor
        (ccl:join-process monitor)
        (process--wait process)))
  (shell-process-exit-status process))
