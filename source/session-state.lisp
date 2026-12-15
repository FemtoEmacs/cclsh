;;;; -- Shell execution context --

(in-package #:cclsh)

(defvar *shell-input-fd* 0 "This shell's input descriptor.")
(defvar *shell-output-fd* 1 "This shell's output descriptor.")
(defvar *shell-error-fd* 2 "This shell's diagnostic descriptor.")
(defvar *shell-session* nil "Shared-server session, or NIL in an ordinary shell.")
(defvar *session-environment* nil "Session environment table, or NIL for libc.")
(defvar *session-process-function* nil "Session native-job protocol adapter.")
(defvar *snippet* nil
  "The value of the last form of the last snippet run by the snippet
   command, usually a closure over the snippet's examples.")
(defvar *backdoor* nil
  "The open backdoor recording of this shell session, or NIL. See
   backdoor.lisp; dispatch consults it for every line.")
