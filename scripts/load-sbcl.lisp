;;;; Offline build loader. ASDF ships with SBCL; all other sources are vendored.
(require :asdf)
(defparameter cl-user::*cclsh-root*
  (uiop:pathname-parent-directory-pathname
   (uiop:pathname-directory-pathname *load-truename*)))
(asdf:initialize-source-registry
 `(:source-registry (:directory ,cl-user::*cclsh-root*)
   (:tree ,(merge-pathnames "vendor/" cl-user::*cclsh-root*))
   :ignore-inherited-configuration))
(asdf:initialize-output-translations
 `(:output-translations (,(merge-pathnames "**/*.*" cl-user::*cclsh-root*) ,(merge-pathnames "build/fasl/**/*.*" cl-user::*cclsh-root*))
   :ignore-inherited-configuration))
(asdf:load-system "cclsh")
