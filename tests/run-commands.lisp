(load (merge-pathnames "../scripts/load-sbcl.lisp" *load-truename*))
(load (merge-pathnames "support/test-cases-core.lisp" *load-truename*))
(load (merge-pathnames "commands.lisp" *load-truename*))
(let* ((*command-root* (concatenate 'string (sb-posix:mkdtemp "/tmp/cclsh-commands-XXXXXX") "/"))
       (success nil))
  (unwind-protect
       (setf success (test-cases:run-registered-tests))
    (uiop:delete-directory-tree (pathname *command-root*) :validate t :if-does-not-exist :ignore))
  (sb-ext:exit :code (if success 0 1)))
