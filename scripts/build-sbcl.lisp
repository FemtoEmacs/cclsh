(load (merge-pathnames "load-sbcl.lisp" *load-truename*))
(in-package #:cclsh)
(defun standalone-toplevel ()
  "Start the compiled shell with runtime arguments and environment, not build state."
  (when (getenv "CCLSH_GUI_HAD_DYLD")
    (if (string= (getenv "CCLSH_GUI_HAD_DYLD") "1")
        (setenv "DYLD_LIBRARY_PATH" (or (getenv "CCLSH_GUI_ORIGINAL_DYLD") ""))
        (unsetenv "DYLD_LIBRARY_PATH"))
    (unsetenv "CCLSH_GUI_HAD_DYLD") (unsetenv "CCLSH_GUI_ORIGINAL_DYLD"))
  (setf *default-pathname-defaults* (uiop:ensure-directory-pathname (sb-posix:getcwd)))
  (let* ((exe (or sb-ext:*runtime-pathname* (ignore-errors (truename (first sb-ext:*posix-argv*)))))
         (dir (and exe (uiop:pathname-directory-pathname exe)))
         (library (and dir
                       (or (probe-file (merge-pathnames "libcolorlisp-tree-sitter.so" dir))
                           (probe-file (merge-pathnames "../lib/cclsh/libcolorlisp-tree-sitter.so" dir))))))
    #+win32 (setf *bundled-program-directory* (and dir (uiop:native-namestring dir)))
    (unless (or library (getenv "COLORLISP_NATIVE_LIBRARY"))
      (format *error-output* "cclsh: missing bundled syntax library beside executable or in ../lib/cclsh/~%")
      (sb-ext:exit :code 70))
    (when (and library (not (getenv "COLORLISP_NATIVE_LIBRARY"))) (setenv "COLORLISP_NATIVE_LIBRARY" (namestring library))))
  (shell-toplevel))
;; Embed highlighting queries so the installed shell never reads build sources.
(dolist (language colorlisp::*languages*)
  (dolist (layer (colorlisp::language--layers language))
    (colorlisp::colorlisp--query-source (second layer))))
(setf *cclsh-version* (string-trim '(#\Space #\Tab #\Newline #\Return) (uiop:read-file-string (merge-pathnames "VERSION" cl-user::*cclsh-root*))))
(setf *lean-directory*
      (let ((text (ignore-errors
                   (string-trim '(#\Space #\Tab #\Newline #\Return)
                                (uiop:read-file-string
                                 (merge-pathnames "build/lean-dir" cl-user::*cclsh-root*))))))
        (and text (plusp (length text)) (string-right-trim "/" text))))
(setf *cclsh-build-commit*
      (or (uiop:getenv "GITHUB_SHA")
          (ignore-errors
            (string-trim '(#\Space #\Newline #\Return)
                         (uiop:run-program '("git" "rev-parse" "--short=12" "HEAD")
                                           :output :string)))))
(setf *default-pathname-defaults* #P"./")
(ensure-directories-exist (merge-pathnames "build/cclsh.new" cl-user::*cclsh-root*))
(sb-ext:save-lisp-and-die
 (namestring (merge-pathnames "build/cclsh.new" cl-user::*cclsh-root*))
 :toplevel #'standalone-toplevel :executable t :save-runtime-options t
 :compression #+sb-core-compression t #-sb-core-compression nil :purify t)
