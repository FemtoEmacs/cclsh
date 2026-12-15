;;;; Run the steps of cclsh -c one at a time, inside SBCL, and print the
;;;; first error of each with a backtrace. The Windows workflow runs this
;;;; after a failed test, because its logs are the only view of Windows.
(load (merge-pathnames "load-sbcl.lisp" *load-truename*))
(in-package #:cclsh)

(defun diagnose (label function)
  "Call FUNCTION, reporting its values or its error and backtrace."
  (format t "~&--- ~a~%" label)
  (force-output)
  (block step
    (handler-bind
        ((serious-condition
           (lambda (condition)
             (format t "ERROR ~a: ~a~%" (type-of condition) condition)
             (sb-debug:print-backtrace :count 25 :stream *standard-output*)
             (force-output)
             (return-from step))))
      (format t "values: ~s~%" (multiple-value-list (funcall function)))))
  (finish-output))

(diagnose "standard handles"
          (lambda () (list *shell-input-fd* *shell-output-fd* *shell-error-fd*)))
(diagnose "console?" (lambda () (list (terminal-tty-p) (terminal-output-tty-p))))
(diagnose "terminal-encoding-setup" #'terminal-encoding-setup)
(diagnose "terminal-shell-attributes-save" #'terminal-shell-attributes-save)
(diagnose "environment-setup" #'environment-setup)
(diagnose "quicklisp-packaged-setup" #'quicklisp-packaged-setup)
(diagnose "environment-package-sync" #'environment-package-sync)
(let ((*package* (find-package '#:cclsh-user)))
  (dolist (line '("(+ 40 2)" "echo cclsh-echo" "cmd /d /c echo cclsh-cmd"
                  "cmd /d /c exit 7"))
    (diagnose (format nil "line ~s" line)
              (lambda () (shell-read-plain (make-string-input-stream line))))
    (diagnose (format nil "dispatch ~s" line)
              (lambda () (dispatch-line line)))))
