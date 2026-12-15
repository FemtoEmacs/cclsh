(defsystem "cclsh"
  :version "2.0.0"
  :author "Lukáš Hozda"
  :license "ISC"
  :encoding :utf-8
  :depends-on ("clinedi" "colordiff" "structlisp"
               #+sbcl "bordeaux-threads"
               #+sbcl "sb-cltl2"
               #+sbcl "sb-posix"
               #+sbcl "trivial-gray-streams"
               #+sbcl "cffi"
               #+(and sbcl win32) "clinedi/win32")
  :components ((:module "source"
                :components
                 (#+sbcl (:file "sbcl/compat")
                 (:file "package" :depends-on (#+sbcl "sbcl/compat"))
                 (:file "session-state" :depends-on ("package"))
                 #+ccl (:file "environment" :depends-on ("package"))
                 #+sbcl (:file "environment" :pathname "sbcl/environment"
                          :depends-on ("session-state"))
                 #+ccl (:file "prewarm" :depends-on ("package" "environment"))
                 #+sbcl (:file "prewarm" :pathname "sbcl/prewarm"
                          :depends-on ("package" "environment"))
                 #+ccl (:file "terminal" :depends-on ("package"))
                 #+(and sbcl (not win32))
                 (:file "terminal" :pathname "sbcl/terminal"
                  :depends-on ("session-state"))
                 #+(and sbcl win32)
                 (:file "terminal" :pathname "sbcl/win32-terminal"
                  :depends-on ("session-state"))
                 #+ccl (:file "process" :depends-on ("package" "environment"))
                 #+(and sbcl (not win32))
                 (:file "process" :pathname "sbcl/process"
                  :depends-on ("package" "environment"))
                 #+(and sbcl win32)
                 (:file "process" :pathname "sbcl/win32-process"
                  :depends-on ("package" "environment"))
                 (:file "lexer"    :depends-on ("package"))
                 (:file "command"  :depends-on ("package" "environment" "lexer"))
                 (:file "jobs"     :depends-on ("command" "terminal" "process"))
                 (:file "expand"   :depends-on ("lexer" "command" "environment"))
                 (:file "highlight" :depends-on ("terminal" "lexer" "command" "expand"))
                 (:file "history"
                  :depends-on ("lexer" "environment" "process"))
                 (:file "prompt"   :depends-on ("terminal" "command" "expand" "environment" "jobs"))
                 (:file "pipeline" :depends-on ("command" "jobs" "session-state"))
                 (:file "directory"
                  :depends-on ("command" "jobs" "expand" "terminal" "pipeline"))
                 (:file "complete" :depends-on ("lexer" "command" "expand" "highlight"))
                 (:file "edit" :depends-on ("command" "jobs" "expand" "environment"))
                 (:file "builtins" :depends-on ("command" "jobs" "expand" "terminal" "history" "complete"))
                 (:file "manual"   :depends-on ("command" "terminal"))
                 (:file "line-editor" :depends-on ("terminal" "highlight" "history" "complete"))
                 (:file "dispatch"
                  :depends-on ("command" "jobs" "expand" "lexer" "highlight"
                               "complete" "directory" "builtins"))
                 (:file "main"
                  :depends-on ("dispatch" "line-editor" "prompt" "directory"
                               "builtins" "pipeline" "jobs" "manual"
                               "prewarm"))
                 (:file "backdoor"
                  :depends-on ("main" "dispatch" "jobs" "directory"))
                 ;; Unix sockets and descriptor passing; Windows has neither.
                 #+(and sbcl (not win32)) (:file "session-server" :pathname "sbcl/session-server"
                          :depends-on ("main" "backdoor")))))
  :description "A system shell running inside Common Lisp")
