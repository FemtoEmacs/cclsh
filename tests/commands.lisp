;;;; Tests against the saved executable, not a second implementation of commands.
(in-package :cl-user)
(defparameter *command-binary* (namestring (truename (or (uiop:getenv "CCLSH_TEST_BINARY") "build/cclsh"))))
(defvar *command-count* 0)
(defvar *command-coverage* (make-hash-table :test #'equal))
(defvar *command-root*)
(defun command-environment (&optional (safe t))
  (append (list (concatenate 'string "HOME=" *command-root*)
                (concatenate 'string "XDG_CONFIG_HOME=" *command-root*)
                (if safe "CCLSH_SAFE=1" "CCLSH_SAFE=") "TERM=dumb" "TERM_PROGRAM=command-tests")
          (remove-if (lambda (entry)
                       (member (subseq entry 0 (position #\= entry))
                               '("HOME" "XDG_CONFIG_HOME" "CCLSH_SAFE" "TERM" "TERM_PROGRAM" "CCLSH_PACKAGE")
                               :test #'equal))
                     (sb-ext:posix-environ))))
(defun shell-case (line &key (status 0) output contains error-contains (input "/dev/null") (safe t))
  (let* ((id (incf *command-count*))
         (out (format nil "~aout-~d" *command-root* id))
         (err (format nil "~aerr-~d" *command-root* id))
         (process (sb-ext:run-program *command-binary* (if (listp line) line (list "-c" line))
                    :search nil :wait nil :input input :output out :error err
                    :directory *command-root* :environment (command-environment safe)))
         (deadline (+ (get-internal-real-time) (* 15 internal-time-units-per-second))))
    (unwind-protect
         (progn
           (loop while (sb-ext:process-alive-p process) do
             (when (> (get-internal-real-time) deadline)
               (error "Command timed out: ~s" line))
             (sleep .01))
           (sb-ext:process-wait process)
           (let ((text (uiop:read-file-string out))
                 (errors (uiop:read-file-string err)))
             (test-cases:check-equal status (sb-ext:process-exit-code process)
               :description (format nil "~s status; stdout=~s stderr=~s" line text errors))
             (when output (test-cases:check-equal output text))
             (when contains (test-cases:check (search contains text) (format nil "~s missing ~s in ~s" line contains text)))
             (when error-contains (test-cases:check (search error-contains errors) errors))
             (values text errors)))
      (when (sb-ext:process-alive-p process) (sb-ext:process-kill process 9))
      (sb-ext:process-close process))))
(defmacro command-test (name commands &body body)
  `(progn
     ,@(loop for command in commands collect `(setf (gethash ,command *command-coverage*) t))
     (test-cases:deftest ,name ,@body)))
(defun nl (text) (concatenate 'string text (string #\Newline)))

(command-test exit-status ("exit")
  (dolist (code '(0 1 7 42 125)) (shell-case (format nil "exit ~d" code) :status code :output ""))
  (shell-case "/usr/bin/false" :status 1)
  (shell-case "(progn (cclsh:run \"/usr/bin/false\") (cclsh:exit))" :status 1))
(command-test command-list ("commands")
  (let ((text (shell-case "commands")))
    (dolist (word '("exit" "help" "cd" "jobs" "ntab")) (test-cases:check (search word text)))))
(command-test help-manual-and-commands ("help")
  (shell-case "help" :contains "help")
  (shell-case "help pipelines" :contains "pipe, capture")
  (dolist (section cclsh::*manual-sections*) (shell-case (format nil "help ~a" (first section)) :contains (first section)))
  (dolist (name '("cd" "exit" "tab" "jobs" "edit")) (shell-case (format nil "help ~a" name) :contains name))
  (shell-case "help no-such-topic-fixture" :status 1 :error-contains "no section"))
(command-test environment-export-unset ("export" "unset")
  (shell-case "export CW_TEST=one CW_OTHER=two" :output "")
  (shell-case "(progn (export \"CW_TEST=ação β 医 😀\") (write-line (getenv \"CW_TEST\")) (unset \"CW_TEST\") (assert (null (getenv \"CW_TEST\"))) (values))" :output (nl "ação β 医 😀"))
  (shell-case "(progn (setf (env \"CW_TEST\") \"with spaces\") (write-line (env \"CW_TEST\")) (values))" :output (nl "with spaces"))
  (shell-case "(progn (export \"CW_TEST=a=b=c\") (write-line (getenv \"CW_TEST\")) (values))" :output (nl "a=b=c"))
  (shell-case "(progn (export \"CW_TEST=\") (assert (equal (getenv \"CW_TEST\") \"\")) (unset \"CW_TEST\" \"CW_MISSING\") (values))" :output "")
  (shell-case "(progn (export \"CW_TEST=inherited\") (run \"/bin/sh\" \"-c\" \"printf %s \\\"$CW_TEST\\\"\") (values))" :output "inherited")
  (shell-case "(progn (setenv \"CW_TEST\" 42) (write-line (getenv \"CW_TEST\")) (values))" :output (nl "42")))
(command-test environment-invalid-names ()
  (dolist (form '("(setenv \"\" \"x\")" "(setenv \"A=B\" \"x\")" "(setenv (format nil \"A~cB\" (code-char 0)) \"x\")"))
    (shell-case form :status 1)))
(command-test environment-nul-values ()
  (shell-case "(setenv \"CW_TEST\" (format nil \"a~cb\" (code-char 0)))" :status 1)
  (shell-case "(progn (setenv \"CW_TEST\" \"keep\") (handler-case (setenv \"CW_TEST\" (format nil \"a~cb\" (code-char 0))) (error () nil)) (assert (equal (getenv \"CW_TEST\") \"keep\")) (values))" :output ""))
(command-test directory-state ("cd")
  (shell-case "(progn (cd \"/\") (assert (equal (getenv \"PWD\") \"/\")) (cd \"-\") (assert (equal (namestring (cclsh::current-directory)) (concatenate 'string (getenv \"PWD\") \"/\"))) (values))")
  (shell-case "(progn (cd \"/\") (cd) (assert (equal (truename (cclsh::current-directory)) (truename (getenv \"HOME\")))) (values))")
  (shell-case "cd /definitely-missing-cclsh-fixture" :status 1 :error-contains "cannot change")
  (shell-case "(progn (unset \"OLDPWD\") (exit (cd \"-\")))" :status 1 :error-contains "OLDPWD"))
(command-test directory-hooks ()
  (shell-case "(let ((seen nil)) (flet ((hook (old new) (push (list old new) seen))) (cclsh:directory-change-hook-add #'hook) (cd \"/\") (assert (= 1 (length seen)))) (values))"))
(command-test rehash-command-cache ("rehash")
  (shell-case "rehash" :output "")
  (shell-case "(progn (run \"/usr/bin/true\") (rehash) (assert (zerop (hash-table-count cclsh::*path-cache*))) (values))" :output ""))
(command-test jobs-empty-and-errors ("jobs" "fg" "bg" "disown")
  (shell-case "jobs" :output "") (shell-case "jobs -l" :output "")
  (shell-case "jobs --bad" :status 1 :error-contains "only supported")
  (dolist (name '("fg" "bg" "disown"))
    (shell-case name :status 1)
    (shell-case (concatenate 'string name " %999999") :status 1)))
(command-test terminal-commands-require-app ("tab" "xtab" "ntab" "ptab")
  (dolist (name '("tab" "xtab" "ntab" "ptab"))
    (shell-case (format nil "(~a)" name) :status 1 :error-contains "require the CCLSH")))
;; Regression command-line-pipe: ls dir | grep name passed | and grep to
;; ls as arguments instead of running a pipeline.
(command-test command-line-pipe ()
  (shell-case "echo alpha beta | grep beta" :output (nl "alpha beta"))
  (shell-case "printf 'a|b\\n' | cat" :output (nl "a|b"))
  (shell-case "echo a \\| b" :output (nl "a | b"))
  (shell-case "echo one | grep two" :status 1 :output "")
  (shell-case "commands | grep ntab" :contains "ntab")
  (shell-case "echo x |" :status 2 :error-contains "on each side")
  (shell-case "echo x | | cat" :status 2 :error-contains "on each side")
  (shell-case "echo x | cat &" :status 2 :error-contains "background"))
(command-test screen-reader-mode ("screen-reader")
  (shell-case "(screen-reader)" :status 1 :error-contains "only the CCLSH")
  (shell-case "(progn (setenv \"TERM_PROGRAM\" \"CCLSH\") (screen-reader))"
              :contains "CCLSH:screen-reader-on:")
  (shell-case "(progn (setenv \"TERM_PROGRAM\" \"CCLSH\") (screen-reader nil))"
              :contains "CCLSH:screen-reader-off:")
  (shell-case "(progn (setenv \"TERM_PROGRAM\" \"CCLSH\") (screen-reader \"loud\"))"
              :status 1 :error-contains "on or off"))
(command-test zoxide-missing ("zoxide-setup")
  (shell-case "(progn (setenv \"PATH\" \"/cclsh-missing-path\") (exit (zoxide-setup)))" :status 127 :error-contains "not found"))
(command-test edit-invalid-definition ("edit")
  (shell-case "(edit 'no-such-function-fixture)" :status 1)
  (shell-case "(edit 42)" :status 1))
(command-test lisp-evaluation ()
  (shell-case "(+ 40 2)" :output (nl "42"))
  (shell-case "(values)" :output "")
  (shell-case "(values 1 2 3)" :output (format nil "1~%2~%3~%"))
  (shell-case "(error \"fixture-error\")" :status 1 :error-contains "fixture-error")
  (shell-case "(no-such-function-fixture)" :status 1 :error-contains "undefined function")
  (shell-case "(+ 1 2))" :status 1))
(command-test external-run-and-command-macro ()
  (shell-case "(run \"/usr/bin/true\")" :output (nl "0"))
  (shell-case "(cmd printf \"%s\" \"hello world\")" :contains "hello world")
  (shell-case "cclsh-no-such-executable-fixture" :status 127)
  (shell-case "(cmd /bin/sh \"-c\" \"exit 23\")" :status 23))
(command-test sequencing-and-short-circuit ()
  (shell-case "(seq (:lisp (write-line \"first\") 0) (:lisp (write-line \"second\") 0))" :output (format nil "first~%second~%0~%"))
  (shell-case "(all (:lisp 7) (:lisp (error \"must not run\")))" :status 7 :output (nl "7"))
  (shell-case "(any (:lisp 0) (:lisp (error \"must not run\")))" :output (nl "0"))
  (shell-case "(any (:lisp 7) (:lisp 9))" :status 9 :output (nl "9")))
(command-test pipeline-and-capture ()
  (shell-case "(pipe (printf \"abc\") (tr \"a-z\" \"A-Z\"))" :output (format nil "ABC0~%"))
  (shell-case "(capture (:lisp (format t \"hello~%~%\")))" :output (format nil "\"hello\"~%0~%"))
  (shell-case "(capture (:lisp (write-string \"ação β 医 😀\")))" :output (format nil "\"ação β 医 😀\"~%0~%"))
  (shell-case "(pipe (:lisp (write-string \"abc\")) (tr \"a-z\" \"A-Z\"))" :contains "ABC")
  (shell-case "(pipe (printf \"abc\") (:lisp (write-line (read-line))))" :contains "abc")
  (shell-case "(pipe (false) (true))" :output (nl "0"))
  (shell-case "(pipe (true) (false))" :status 1 :output (nl "1")))
(command-test redirects-and-unicode-paths ()
  (shell-case "(progn (pipe (printf \"first\") (to \"ação file.txt\")) (pipe (printf \"second\") (append-to \"ação file.txt\")) (multiple-value-bind (text status) (capture (from \"ação file.txt\") (cat)) (assert (equal text \"firstsecond\")) (assert (zerop status))) (values))" :output "")
  (shell-case "(progn (pipe (sh \"-c\" \"printf err >&2\") (error-to \"error.txt\")) (assert (equal (uiop:read-file-string \"error.txt\") \"err\")) (values))" :output "")
  (shell-case "(capture (sh \"-c\" \"printf err >&2\") (merge-error))" :contains "err"))
(command-test shell-quoting-and-empty-arguments ()
  (shell-case "printf '<%s>' ''" :output "<>")
  (shell-case "printf '<%s>' 'two words'" :output "<two words>")
  (shell-case "printf '<%s>' \"ação β 医 😀\"" :output "<ação β 医 😀>")
  (shell-case "printf '<%s>' a\\ b" :output "<a b>"))
(command-test deterministic-argument-roundtrips ()
  (dolist (word '("" "a" "with spaces" "a'b" "a\"b" "a\\b" "ação β 医 😀" "-n" "*?[]"))
    (shell-case (format nil "(progn (run ~s ~s ~s) (values))" "/usr/bin/printf" "<%s>" word)
                :output (format nil "<~a>" word))))
(command-test function-completion-regressions ()
  (shell-case (format nil "(progn (load ~s) (values))" (namestring (truename "tests/lisp-completion.lisp"))) :contains "PASS:"))
(defun fixture-file (name text &optional executable)
  (let ((path (concatenate 'string *command-root* name)))
    (ensure-directories-exist path)
    (with-open-file (stream path :direction :output :if-exists :supersede :external-format :utf-8)
      (write-string text stream))
    (when executable (sb-posix:chmod path #o700))
    path))
(command-test startup-options-and-script-arguments ()
  (shell-case '("--version") :contains "SBCL")
  (shell-case '("--help") :contains "usage")
  (shell-case '("--not-an-option-fixture") :status 0 :output "")
  (let ((path (fixture-file "argument script.lisp" "(progn (write-line (format nil \"~{~a~^|~}\" (rest *argv*))) (values))")))
    (shell-case (list path "-x" "two words" "ação") :output (nl "-x|two words|ação"))))
(command-test registered-custom-command ()
  (shell-case "(progn (defcommand test-add (a b) (+ (parse-integer a) (parse-integer b))) (assert (= 42 (test-add \"20\" \"22\"))) (values))" :output "")
  (shell-case "(progn (defcommand test-emit (&rest args) (format t \"~{<~a>~}\" args) 0) (cmd test-emit \"a b\" \"\") (values))" :output (nl "<a b><>"))
  (shell-case "(progn (defcommand test-emit (arg) (write-string arg) 0) (capture (test-emit \"builtin pipe\")))" :output (format nil "\"builtin pipe\"~%0~%")))
(command-test zoxide-fixture-and-navigation ("z" "zi")
  (let* ((path (fixture-file "zoxide" (format nil "#!/bin/sh~%case \"$1\" in~%add) exit 0;;~%query) printf '/\\n';;~%*) exit 9;;~%esac~%") t))
         (directory (namestring (uiop:pathname-directory-pathname path))))
    (shell-case
     (format nil "(progn (setenv ~s ~s) (assert (zerop (zoxide-setup))) (assert (zerop (zoxide-setup))) (assert (zerop (z ~s))) (assert (equal (namestring (cclsh::current-directory)) ~s)) (cd (getenv ~s)) (assert (zerop (zi ~s))) (assert (equal (namestring (cclsh::current-directory)) ~s)) (values))"
             "PATH" directory "fixture-keyword" "/" "HOME" "fixture-query" "/")
     :output "")))
(command-test glob-and-directory-spaces ()
  (fixture-file "glob-a.txt" "a") (fixture-file "glob-b.txt" "b")
  (shell-case "(let ((matches (sort (glob \"glob-*.txt\") #'string<))) (assert (equal matches '(\"glob-a.txt\" \"glob-b.txt\"))) (values))" :output "")
  (shell-case "(assert (equal (glob \"no-match-fixture-*.zzz\") '(\"no-match-fixture-*.zzz\")))" :output (nl "NIL"))
  (let ((path (concatenate 'string *command-root* "directory with spaces/")))
    (ensure-directories-exist path)
    (shell-case (format nil "(progn (cd ~s) (assert (equal (truename (cclsh::current-directory)) (truename ~s))) (values))" path path) :output "")))
(command-test syntax-errors ()
  (dolist (form '("(+ 1" "printf 'unterminated" "(pipe (to \"x\") (printf \"bad\"))" "(pipe (printf \"x\") (from \"no-file\"))"))
    (shell-case form :status 1)))
(command-test output-error-and-append ()
  (shell-case "(progn (pipe (sh \"-c\" \"printf a >&2\") (error-to \"append-error.txt\")) (pipe (sh \"-c\" \"printf b >&2\") (error-append-to \"append-error.txt\")) (assert (equal (uiop:read-file-string \"append-error.txt\") \"ab\")) (values))" :output "")
  (shell-case "(pipe (from \"no-such-input-fixture\") (cat))" :status 1))
(command-test nul-process-arguments ()
  (shell-case "(run \"/usr/bin/printf\" \"%s\" (format nil \"a~cb\" (code-char 0)))" :status 1))
(command-test environment-lookup-and-removal-nul ()
  (shell-case "(getenv (format nil \"HOME~cignored\" (code-char 0)))" :status 1)
  (shell-case "(unset (format nil \"HOME~cignored\" (code-char 0)))" :status 1))
(command-test edit-selection-and-filenames ()
  (let* ((base (concatenate 'string *command-root* "editors/"))
         (target (namestring (merge-pathnames "notes ação.md" (truename *command-root*)))))
    (ensure-directories-exist base)
    (labels ((editor (name)
               (fixture-file (concatenate 'string "editors/" name)
                             (format nil "#!/bin/sh~%printf '~a'~%printf '<%s>' \"$@\"~%printf '\\n'~%exit 0~%" name) t))
             (invoke (expected &optional (file t))
               (shell-case
                (format nil "(progn (setf cclsh::*file-editor-search-apps* nil cclsh::*file-editor-search-standard-locations* nil) (setenv ~s ~s) (edit~a) (values))"
                        "PATH" base (if file (format nil " ~s" "notes ação.md") ""))
                :output (nl expected))))
      (editor "nvim") (invoke (format nil "nvim<~a>" target))
      (editor "emacs") (invoke (format nil "emacs<-nw><~a>" target))
      (editor "chezweb") (invoke (format nil "chezweb<~a>" target))
      (invoke "chezweb<>" nil)
      (fixture-file "editors/chezweb" (format nil "#!/bin/sh~%exit 23~%") t)
      (shell-case (format nil "(progn (setenv ~s ~s) (edit ~s))" "PATH" base "new-file.md") :status 23))))
(command-test edit-recommends-chezweb ()
  (shell-case "(progn (setf (symbol-function 'cclsh::file-editor--program) (lambda (name) (declare (ignore name)) nil)) (edit \"new.md\"))"
              :status 127 :error-contains "install Chezweb"))
(command-test editor-discovery-path-precedence ()
  (let ((path (fixture-file "path-editors/emacs" (format nil "#!/bin/sh~%exit 0~%") t)))
    (shell-case (format nil "(progn (setenv ~s ~s) (assert (equal (cclsh::file-editor--program ~s) ~s)) (values))"
                        "PATH" (namestring (uiop:pathname-directory-pathname path)) "emacs" path) :output "")))
#+darwin
(command-test mac-editor-app-discovery ()
  (shell-case "(let* ((home (uiop:ensure-directory-pathname (getenv \"HOME\"))) (app (merge-pathnames \"Applications/Emacs.app/Contents/MacOS/Emacs\" home))) (ensure-directories-exist app) (with-open-file (s app :direction :output :if-exists :supersede) (write-line \"#!/bin/sh\" s) (write-line \"exit 0\" s)) (sb-posix:chmod (namestring app) #o700) (setenv \"PATH\" \"/no-path-editors\") (setf cclsh::*file-editor-search-standard-locations* nil) (assert (equal (cclsh::file-editor--program \"emacs\") (namestring app))) (values))" :output ""))
(command-test editor-discovery-follows-runtime-home ()
  (let ((homes nil) (links nil))
    (dolist (name '("account-a" "account with spaces"))
      (let* ((home (concatenate 'string *command-root* name "/"))
             (program (fixture-file (concatenate 'string name "/source/chezweb")
                                    (format nil "#!/bin/sh~%exit 0~%") t))
             (link (concatenate 'string home ".local/bin/chezweb")))
        (ensure-directories-exist link)
        (sb-posix:symlink program link)
        (push home homes) (push link links)))
    ;; Change HOME twice within the SAME process: no build-user or first-user cache.
    (shell-case
     (format nil "(progn (setenv ~s ~s) (loop for home in '~s for expected in '~s do (setenv ~s home) (assert (equal (cclsh::file-editor--program ~s) expected))) (values))"
             "PATH" "/no-path-editors" homes links "HOME" "chezweb") :output "")))
(command-test pipeline-backpressure-and-lengths ()
  (dolist (size '(0 1 1024 65536 262144))
    (shell-case (format nil "(multiple-value-bind (text status) (capture (:lisp (write-string (make-string ~d :initial-element #\\x))) (wc \"-c\")) (assert (zerop status)) (assert (= ~d (parse-integer text))) (values))" size size) :output "")))
(command-test sequential-status-invariants ()
  (dolist (code '(0 1 2 7 42))
    (shell-case (format nil "(all (:lisp ~d) (:lisp 0))" code) :status code :output (nl (princ-to-string code)))
    (shell-case (format nil "(seq (:lisp ~d) (:lisp 0))" code) :output (nl "0"))
    (shell-case (format nil "(any (:lisp ~d) (:lisp 0))" code) :output (nl "0"))))
(command-test environment-rejected-input-is-atomic ()
  (shell-case "(progn (setenv \"CW_TEST\" \"keep\") (handler-case (unset (format nil \"CW_TEST~cignored\" (code-char 0))) (error () nil)) (assert (equal (getenv \"CW_TEST\") \"keep\")) (values))" :output ""))
(command-test job-continuation-generation-guard ()
  (dolist (state '(:stopped :running :exited :signaled))
    (dolist (generation '(0 1 9))
      (let ((process (cclsh::process--make 0)))
        (setf (cclsh::shell-process-state process) state
              (cclsh::shell-process-generation process) generation)
        ;; A resume acknowledgement must never overwrite a newer event.
        (cclsh::shell-process-note-continued process (1- generation))
        (test-cases:check-equal state (cclsh::shell-process-state process))
        (test-cases:check-equal generation (cclsh::shell-process-generation process))
        (cclsh::shell-process-note-continued process generation)
        (test-cases:check-equal (if (eq state :stopped) :running state)
                                (cclsh::shell-process-state process))))))
(command-test kill-wait-delayed-stop ()
  ;; Model waitpid publishing the old stop after kill saw a running job.
  (let* ((process (cclsh::process--make 0))
         (job (cclsh::job-make :processes (list process)
                               :process-group 12345))
         (original (fdefinition 'cclsh::process-group-kill))
         (signals nil)
         (term (cclsh::job--signal-number "TERM")))
    (setf (cclsh::job-monitors-started job) t)
    (unwind-protect
         (progn
           (setf (fdefinition 'cclsh::process-group-kill)
                 (lambda (group signal)
                   (test-cases:check-equal 12345 group)
                   (push signal signals)
                   (when (= signal cclsh::+sigcont+)
                     (cclsh::process--publish-state process :signaled term))
                   (values t nil)))
           (test-cases:check (cclsh::job--kill-job job term))
           (cclsh::process--publish-state process :stopped
                                         cclsh::+sigtstp+)
           (test-cases:check-equal (+ 128 term)
                                  (cclsh::job--wait-done job))
           (test-cases:check-equal (list term cclsh::+sigcont+)
                                  (reverse signals)))
      (setf (fdefinition 'cclsh::process-group-kill) original))))
(command-test incomplete-shell-forms ()
  (dolist (line (list "printf \"unterminated" (concatenate 'string "printf x" (string #\\))))
    (shell-case line :status 1 :error-contains "incomplete")))
;;; Regressions for bugs found by the larger suite, and the added builtins.
(defun lines (&rest strings) (format nil "~{~a~%~}" strings))
(command-test exit-rejects-non-integer-status ("exit")
  (shell-case "exit abc" :status 2 :error-contains "numeric argument required")
  (shell-case "exit 12abc" :status 2 :error-contains "numeric argument required")
  (shell-case (lines "exit abc" "echo still running") :output (nl "still running"))
  (shell-case "exit 256" :status 0)
  (shell-case "exit -1" :status 255)
  (shell-case "(exit \"9\")" :status 9))
(command-test break-reports-instead-of-quitting ()
  (shell-case "(break)" :status 1 :error-contains "break")
  (shell-case "(progn (break \"fixture-break\") (write-line \"not reached\"))" :status 1 :output "" :error-contains "fixture-break")
  (shell-case (lines "(break)" "echo after break") :output (nl "after break"))
  (shell-case "(invoke-debugger (make-condition 'simple-error :format-control \"fixture-debugger\"))" :status 1 :error-contains "fixture-debugger")
  (shell-case (lines "(pipe (:lisp (break \"stage-break\")) (cat))" "echo after stage") :output (nl "after stage") :error-contains "stage-break"))
(command-test lisp-background-rejected-before-evaluation ()
  (shell-case "(write-line \"must not run\") &" :status 1 :output "" :error-contains "cannot background a Lisp form")
  (shell-case "(list \"&\")" :output (nl "(\"&\")"))
  (shell-case "(+ 1 2) ; trailing comment &" :output (nl "3"))
  (shell-case "(list '\\&)" :output (nl "(&)")))
(command-test command-string-runs-every-line ()
  (shell-case (lines "echo a" "echo b") :output (lines "a" "b"))
  (shell-case (lines "(progn" " (write-line \"multi\")" " (values))" "echo line") :output (lines "multi" "line"))
  (shell-case (lines "exit 3" "echo not reached") :status 3 :output "")
  (shell-case (lines "/usr/bin/false" "echo $?") :output (nl "1")))
(command-test script-stdin-is-process-input ()
  (let ((script (fixture-file "stdin-script.sh.lisp" (lines "(progn (write-line (read-line)) (values))" "echo next script line")))
        (input (fixture-file "stdin-input.txt" (lines "from standard input"))))
    (shell-case (list script) :input input :output (lines "from standard input" "next script line"))
    (shell-case (lines "(progn (write-line (read-line)) (values))" "echo next command line") :input input
                :output (lines "from standard input" "next command line"))))
(command-test incomplete-lisp-at-end-of-input ()
  (shell-case '() :input (fixture-file "incomplete.txt" (lines "echo before" "(+ 1"))
              :status 1 :output (nl "before") :error-contains "incomplete Lisp form")
  (shell-case "(+ 1" :status 1 :error-contains "incomplete Lisp form"))
(command-test children-get-default-sigpipe ()
  (multiple-value-bind (text errors) (shell-case "(pipe (yes) (head \"-1\"))" :output (lines "y" "0"))
    (declare (ignore text))
    (test-cases:check (not (search "Broken pipe" errors)) errors)))
(command-test executable-without-shebang-and-permissions ()
  (fixture-file "no-shebang" (lines "echo ran by sh \"$1\"") t)
  (fixture-file "not-executable.sh" (lines "echo must not run"))
  (shell-case "./no-shebang arg" :output (nl "ran by sh arg"))
  (shell-case "./not-executable.sh" :status 126 :output "" :error-contains "permission denied")
  (shell-case "./no-such-file-fixture" :status 127 :error-contains "command not found"))
(command-test status-and-pid-variables ()
  (shell-case (lines "/usr/bin/false" "echo $? \"$?\" '$?'") :output (nl "1 1 $?"))
  (multiple-value-bind (text) (shell-case (lines "echo $$" "(progn (write-line (princ-to-string (ccl::getpid))) (values))"))
    (let ((first (subseq text 0 (position #\Newline text))))
      (test-cases:check (plusp (length first)) text)
      (test-cases:check-equal (lines first first) text))))
(command-test kill-builtin ("kill")
  (shell-case "kill" :status 2 :error-contains "usage")
  (shell-case "kill -9" :status 2 :error-contains "no target")
  (shell-case "kill -s BOGUS 1" :status 2 :error-contains "invalid signal")
  (shell-case "kill %9" :status 1 :error-contains "no such job")
  (shell-case "kill not-a-target" :status 1 :error-contains "target")
  (shell-case "kill -l 143" :output (nl "TERM"))
  (shell-case "kill -l 143junk" :status 1 :error-contains "invalid signal")
  (shell-case "kill -l" :contains "TERM")
  (shell-case "kill -0 $$")
  (shell-case "kill -s 0 $$")
  (shell-case (lines "sleep 30 &" "kill %1" "wait %1") :status 143)
  (shell-case (lines "sleep 30 &" "kill -KILL %sleep" "wait %1") :status 137)
  (shell-case (lines "sleep 30 &" "(kill \"-INT\" \"%1\")" "wait %1") :status 130 :output (nl "0")))
(command-test wait-builtin ("wait")
  (shell-case "wait")
  (shell-case "wait %9" :status 127 :error-contains "no such job")
  (shell-case (lines "sh -c \"sleep 0.2; exit 7\" &" "wait %1") :status 7)
  (shell-case (lines "sh -c \"sleep 0.2; echo job done\" &" "wait" "echo after wait") :output (lines "job done" "after wait"))
  (shell-case (lines "sh -c \"sleep 0.2; echo by pid\" &" "(wait (cclsh::shell-process-pid (first (cclsh::job-processes (first cclsh::*jobs*)))))")
              :output (lines "by pid" "0")))
(command-test directory-stack ("pushd" "popd" "dirs")
  (shell-case "popd" :status 1 :error-contains "empty")
  (shell-case "pushd" :status 1 :error-contains "no other directory")
  (shell-case "pushd /no-such-directory-fixture" :status 1)
  (shell-case "dirs -x" :status 2)
  (shell-case (lines "cd /" "pushd /usr" "dirs -v" "pushd" "popd" "dirs -c" "dirs")
              :output (lines "/usr /" " 0  /usr" " 1  /" "/ /usr" "/usr" "/usr"))
  (shell-case (lines "cd /" "(pushd \"/usr\")" "(popd)" "(progn (write-line (getenv \"PWD\")) (values))")
              :output (lines "/usr /" "0" "/" "0" "/")))
(command-test type-builtin ("shell-type")
  (shell-case "type cd type" :output (lines "cd is a shell builtin" "type is a shell builtin"))
  (shell-case "type sh" :contains "sh is /")
  (shell-case "type mapcar defun" :output (lines "mapcar is a Lisp function" "defun is a Lisp macro"))
  (shell-case "type no-such-command-fixture" :status 1 :error-contains "not found")
  (shell-case "help type" :contains "Usage: type"))
(command-test source-builtin ("shell-source")
  (fixture-file "sourced.sh.lisp" (lines "cd /" "export SOURCED_FIXTURE=yes" "(defun sourced-fixture () 42)" "(values)"))
  (fixture-file "args.sh.lisp" (lines "(progn (write-line (format nil \"~{~a~^|~}\" (rest *argv*))) (values))"))
  (fixture-file "status.sh.lisp" (lines "/usr/bin/false"))
  (shell-case (lines "source sourced.sh.lisp" "echo $PWD $SOURCED_FIXTURE" "(sourced-fixture)")
              :output (lines "SOURCED-FIXTURE" "/ yes" "42"))
  (shell-case ". args.sh.lisp one 'two words'" :output (nl "one|two words"))
  (shell-case "source status.sh.lisp" :status 1)
  (shell-case "source no-such-script-fixture" :status 1 :error-contains "cannot read"))
(command-test history-builtin ("shell-history")
  (shell-case "history" :output "")
  (shell-case "history -3" :status 2)
  (shell-case (lines "(progn (vector-push-extend \"one\" cclsh::*history*) (vector-push-extend \"two\" cclsh::*history*) (values))" "history 1" "history")
              :output (lines "    2  two" "    1  one" "    2  two")))
(command-test umask-builtin ("shell-umask")
  (shell-case (lines "umask 027" "umask" "(run \"/bin/sh\" \"-c\" \"umask\")") :output (lines "0027" "0027" "0"))
  (shell-case "umask 9" :status 2 :error-contains "octal")
  (shell-case "umask 77777" :status 2))
(command-test commands-lists-registered-names ()
  (let ((text (shell-case "commands")))
    (dolist (word '("type " "source " ". " "history " "umask " "kill " "wait " "pushd " "popd " "dirs "))
      (test-cases:check (search word text) (format nil "commands misses ~a" word)))))
(defun backdoor-recordings ()
  (directory (concatenate 'string *command-root* ".cclsh/recordings/*.sexp")))
(defun backdoor-entries (path)
  (with-open-file (stream path)
    (with-standard-io-syntax
      (let ((*read-eval* nil))
        (loop for entry = (read stream nil stream) until (eq entry stream) collect entry)))))
(command-test backdoor-recording-and-replay ("backdoor" "backdoor-replay")
  (uiop:delete-directory-tree (uiop:ensure-directory-pathname (concatenate 'string *command-root* ".cclsh/"))
                              :validate t :if-does-not-exist :ignore)
  (shell-case "backdoor sideways" :status 2 :error-contains "expected on or off")
  (shell-case "backdoor off" :error-contains "already off")
  (test-cases:check (null (probe-file (concatenate 'string *command-root* ".cclsh/"))) "off created the folder")
  (shell-case (lines "(backdoor)" "echo hello" "(+ 40 2)" "; a comment is not recorded" "(error \"fixture boom\")"
                     "/usr/bin/false" "(break)" "(backdoor)" "echo not recorded")
              :output (lines "0" "hello" "42" "0" "not recorded") :error-contains "backdoor: off, 5 lines recorded")
  (let* ((folder (concatenate 'string *command-root* ".cclsh/"))
         (paths (backdoor-recordings))
         (entries (and paths (backdoor-entries (first paths)))))
    (test-cases:check-equal 1 (length paths))
    (dolist (path (list folder (concatenate 'string folder "recordings/")))
      (test-cases:check-equal #o700 (logand #o777 (sb-posix:stat-mode (sb-posix:stat path))) :description path))
    (test-cases:check-equal #o600 (logand #o777 (sb-posix:stat-mode (sb-posix:stat (namestring (first paths))))))
    (test-cases:check (probe-file (concatenate 'string folder "backdoor.lisp")) "no settings file")
    (test-cases:check-equal :recording (first (first entries)))
    (test-cases:check-equal nil (getf (first entries) :environment))
    (test-cases:check-equal '("echo hello" "(+ 40 2)" "(error \"fixture boom\")" "/usr/bin/false" "(break)")
                            (mapcar (lambda (entry) (getf entry :input)) (remove :entry entries :key #'first :test-not #'eq)))
    (test-cases:check-equal '(0 0 1 1 1)
                            (mapcar (lambda (entry) (getf entry :status)) (remove :entry entries :key #'first :test-not #'eq)))
    (test-cases:check-equal (nl "42") (getf (third entries) :output))
    (test-cases:check-equal (nl "cclsh: fixture boom") (getf (fourth entries) :errors))
    (test-cases:check-equal '(:end) (list (first (car (last entries)))))
    ;; Replaying an unchanged recording matches everywhere.
    (shell-case (format nil "(backdoor-replay ~s)" (namestring (first paths)))
                :contains "(:replayed 5 :matched 5 :differed 0)")
    ;; A recorded status that no longer holds is reported, with status 1.
    (let ((text (uiop:read-file-string (first paths))))
      (with-open-file (stream (first paths) :direction :output :if-exists :supersede)
        (write-string (uiop:frob-substrings text '(":STATUS 1 :MS") (lambda (match emit) (declare (ignore match)) (funcall emit ":STATUS 7 :MS"))) stream)))
    (shell-case (format nil "(exit (backdoor-replay ~s))" (namestring (first paths)))
                :status 1 :contains ":differed 3)"))
  (shell-case "backdoor-replay no-such-recording.sexp" :status 1 :error-contains "cannot read")
  ;; Malformed settings are reported and the defaults used; a recording still starts.
  (with-open-file (stream (concatenate 'string *command-root* ".cclsh/backdoor.lisp") :direction :output :if-exists :supersede)
    (write-string "(:max-output" stream))
  (shell-case (lines "(backdoor)" "echo two" "(backdoor :off)") :error-contains "backdoor: ignoring")
  (test-cases:check-equal 2 (length (backdoor-recordings)))
  ;; :record-environment t stores the environment in the header.
  (with-open-file (stream (concatenate 'string *command-root* ".cclsh/backdoor.lisp") :direction :output :if-exists :supersede)
    (write-string "(:max-output 10 :record-environment t)" stream))
  (shell-case (lines "(backdoor)" "(write-string (make-string 30 :initial-element #\\x))" "(backdoor)"))
  (let* ((newest (first (sort (backdoor-recordings) #'string> :key #'namestring)))
         (entries (backdoor-entries newest)))
    (test-cases:check (getf (first entries) :environment) "environment missing")
    (test-cases:check (search "...[truncated]" (getf (second entries) :output)) (getf (second entries) :output))))
(command-test snippet-builtin ("shell-snippet")
  (fixture-file "tab.snippet.lisp"
                (lines ";;; a closure over its examples"
                       "(defparameter *snippet-noise* 42)"
                       "(let ((names (list \"notes.txt\" \"a b\")))"
                       "  (lambda (&optional (names names))"
                       "    (dolist (name names)"
                       "      (format t \"~a~%\" (completion--escape name)))))"))
  (fixture-file "value.snippet.lisp" (lines "(+ 40 2)"))
  (fixture-file "error.snippet.lisp" (lines "(error \"snippet fixture boom\")"))
  ;; Read in the cclsh package, values not printed, the closure called.
  (shell-case "snippet tab.snippet.lisp" :output (lines "notes.txt" "a\\ b"))
  ;; The closure stays in *snippet* and takes new examples.
  (shell-case (lines "snippet tab.snippet.lisp" "(funcall *snippet* '(\"x*y\"))")
              :output (lines "notes.txt" "a\\ b" "x\\*y" "NIL"))
  ;; It runs in the shell's own environment.
  (fixture-file "env.snippet.lisp" (lines "(write-line (getenv \"SNIPPET_FIXTURE\"))" "(values)"))
  (shell-case (lines "export SNIPPET_FIXTURE=inherited" "snippet env.snippet.lisp")
              :output (nl "inherited"))
  (shell-case (lines "(snippet \"value.snippet.lisp\")" "*snippet*") :output (lines "0" "42"))
  (shell-case "snippet error.snippet.lisp" :status 1 :error-contains "snippet fixture boom")
  (shell-case (lines "snippet error.snippet.lisp" "echo still here") :output (nl "still here"))
  (shell-case "snippet no-such-snippet.lisp" :status 1 :error-contains "cannot read")
  (shell-case "help scripting" :contains "snippet FILE runs"))
(command-test lean-folder-in-path ()
  (let ((lean (namestring (ensure-directories-exist
                           (concatenate 'string *command-root* "lean bin/")))))
    ;; Appended once, after the user's own folders; a missing folder is ignored.
    (shell-case (format nil "(progn (setf cclsh::*lean-directory* ~s) (setenv \"PATH\" \"/usr/bin:/bin\") (cclsh::environment-add-lean) (cclsh::environment-add-lean) (write-line (getenv \"PATH\")) (values))"
                        (string-right-trim "/" lean))
                :output (nl (concatenate 'string "/usr/bin:/bin:" (string-right-trim "/" lean))))
    (shell-case (format nil "(progn (setf cclsh::*lean-directory* ~s) (setenv \"PATH\" \"/bin\") (cclsh::environment-add-lean) (write-line (getenv \"PATH\")) (values))"
                        (concatenate 'string *command-root* "no-such-lean"))
                :output (nl "/bin"))))
;; The Windows build stopped at SIGCONT in sbcl/terminal.lisp: Windows
;; has no Unix signals, so it now loads sbcl/win32-terminal.lisp and
;; sbcl/win32-process.lisp instead. Each must define every public name of
;; its Unix twin, or the shared code would call an undefined function.
(defun backend-defined-names (file)
  "Public names defined at top level in FILE, read as text, since the
   Windows files name packages that exist only on Windows."
  (with-open-file (in (merge-pathnames file (uiop:getcwd)))
    (loop for line = (read-line in nil) while line
          for words = (uiop:split-string line :separator '(#\Space))
          when (and (second words)
                    (member (first words)
                            '("(defun" "(defmacro" "(defconstant" "(defvar"
                              "(defparameter" "(define-condition" "(defstruct")
                            :test #'string=))
            append (let ((name (string-trim "()" (second words))))
                     (unless (or (search "--" name) (zerop (length name)))
                       (list name))))))
(test-cases:deftest windows-backends-match-unix
  (dolist (pair '(("source/sbcl/terminal.lisp" "source/sbcl/win32-terminal.lisp")
                  ("source/sbcl/process.lisp" "source/sbcl/win32-process.lisp")))
    (let ((windows (backend-defined-names (second pair))))
      (dolist (name (backend-defined-names (first pair)))
        ;; Unix-only constants: the ioctl request, waitpid flags, fcntl and
        ;; POSIX_SPAWN settings that the Windows backend has no use for.
        (unless (or (eql 0 (search "+process-spawn-" name))
                    (member name '("+winsize-ioctl+" "+process-wuntraced+"
                                   "+process-wcontinued+"
                                   "+process-f-duplicate-cloexec+")
                            :test #'string=))
          (test-cases:check (member name windows :test #'string-equal)
            (format nil "~a lacks ~a" (second pair) name)))))))
;; Must remain last: every currently registered builtin needs an explicit test.
(test-cases:deftest builtin-coverage-gate
  (let ((seen nil))
    (do-symbols (symbol (find-package :cclsh))
      (when (and (boundp symbol) (typep (symbol-value symbol) 'cclsh:command))
        (let ((name (string-downcase (symbol-name symbol))))
          (pushnew name seen :test #'equal)
          (test-cases:check (gethash name *command-coverage*) (format nil "No command tests registered for ~a" name)))))
    (format t "Builtin coverage: ~{~a~^, ~}~%" (sort seen #'string<))))

(command-test home-rc-precedence-and-safe-mode ()
  (let ((legacy (fixture-file "cclsh/startup.lisp" "(setenv \"CCLSH_RC_TEST\" \"legacy\")"))
        (rc nil))
    (unwind-protect
         (progn
           (shell-case '("-lc" "(getenv \"CCLSH_RC_TEST\")")
                       :safe nil :output (nl "\"legacy\""))
           (setf rc (fixture-file ".cclshrc" "(setenv \"CCLSH_RC_TEST\" \"home rc\")"))
           (shell-case '("-lc" "(getenv \"CCLSH_RC_TEST\")")
                       :safe nil :output (nl "\"home rc\""))
           (shell-case '("-lc" "(getenv \"CCLSH_RC_TEST\")") :output (nl "NIL"))
           (shell-case '("-c" "(getenv \"CCLSH_RC_TEST\")") :safe nil :output (nl "NIL"))
           (fixture-file ".cclshrc" "(error \"rc-fixture-error\")")
           (shell-case '("-lc" "echo prompt-survives") :safe nil
                       :output (nl "prompt-survives") :error-contains "rc-fixture-error"))
      (when rc (delete-file rc))
      (delete-file legacy))))

(command-test inherit-path-probe-and-editor-discovery ()
  (let* ((directory (concatenate 'string *command-root* "shared editors ação/"))
         (path (concatenate 'string directory ":/usr/bin:/bin"))
         (shell (fixture-file "shell with spaces"
                  (format nil "#!/bin/sh~%test \"$1\" = -lic || exit 8~%printf 'startup noise\\n'~%PATH='~a'~%export PATH~%eval \"$2\"~%printf 'after noise\\n'~%" path) t)))
    (fixture-file "shared editors ação/chezweb" (format nil "#!/bin/sh~%echo chezweb-path-ok~%") t)
    (shell-case
     (format nil "(progn (inherit-path-from-shell ~s) (assert (equal (getenv ~s) ~s)) (run ~s) (values))"
             shell "PATH" path "chezweb") :output (nl "chezweb-path-ok"))
    (let ((rc (fixture-file ".cclshrc" (format nil "(inherit-path-from-shell ~s)" shell))))
      (unwind-protect
           (shell-case '("-lc" "chezweb") :safe nil :output (nl "chezweb-path-ok"))
        (delete-file rc)))
    (let ((failed (fixture-file "failing-shell" (format nil "#!/bin/sh~%exit 9~%") t))
          (missing (fixture-file "no-probe-shell" (format nil "#!/bin/sh~%echo no-probe~%") t)))
      (dolist (probe (list failed missing))
        (shell-case
         (format nil "(let ((before (getenv ~s)) (failed nil)) (handler-case (inherit-path-from-shell ~s) (error () (setf failed t))) (assert failed) (assert (equal before (getenv ~s))) (values))"
                 "PATH" probe "PATH") :output "")))))

(command-test configure-creates-home-rc-without-overwriting ()
  (let* ((shell (fixture-file "login shells/zsh"
                  (format nil "#!/bin/sh~%eval \"$2\"~%") t))
         (legacy (fixture-file "cclsh/startup.lisp" "(setenv \"CCLSH_OLD_RC\" \"preserved\")"))
         (rc (concatenate 'string *command-root* ".cclshrc")))
    (unwind-protect
         (progn
           (shell-case (list "--configure" shell) :contains "Created")
           (let ((contents (uiop:read-file-string rc)))
             (test-cases:check (search shell contents))
             (test-cases:check (search "inherit-path-from-shell" contents))
             (test-cases:check-equal #o600 (logand #o777 (sb-posix:stat-mode (sb-posix:stat rc))))
             (shell-case '("-lc" "(getenv \"CCLSH_OLD_RC\")")
                         :safe nil :output (nl "\"preserved\""))
             (shell-case '("--configure" "/bin/bash") :output "")
             (test-cases:check-equal contents (uiop:read-file-string rc))))
      (when (probe-file rc) (delete-file rc))
      (delete-file legacy))))

(command-test bash-interactive-path-probe ()
  (let ((shell (fixture-file "interactive-shell"
                 (format nil "#!/bin/sh~%test \"$1\" = -ic || exit 8~%PATH='/interactive/path:/bin'~%export PATH~%eval \"$2\"~%") t)))
    (shell-case (format nil "(progn (inherit-path-from-shell ~s :login nil) (assert (equal (getenv ~s) ~s)) (values))"
                        shell "PATH" "/interactive/path:/bin") :output "")))

(command-test path-import-preserves-tab-environment ()
  (let ((shell (fixture-file "session-path-shell"
                  (format nil "#!/bin/sh~%eval \"$2\"~%") t)))
    (shell-case
     (format nil "(let ((before (getenv ~s))) (let ((cclsh::*session-environment* (make-hash-table :test (quote equal)))) (setenv ~s ~s) (inherit-path-from-shell ~s) (assert (equal (getenv ~s) ~s))) (assert (equal (getenv ~s) before)) (values))"
             "PATH" "PATH" "/session-only:/bin" shell "PATH" "/session-only:/bin" "PATH")
     :output "")))

(test-cases:deftest portable-directory-listing-with-spaces
  (fixture-file "listing folder/visible.txt" "data")
  (shell-case "(cclsh::directory-listing)" :contains "listing folder/")
  (shell-case "(cclsh::directory-listing \"listing folder\")"
              :contains "visible.txt")
  (shell-case "(cclsh::directory-listing \"listing folder/visible.txt\")"
              :contains "visible.txt")
  (shell-case "(cclsh::directory-listing \"missing-listing-folder\")"
              :error-contains "No such file or directory"))

(command-test pwd-without-external-program ("shell-pwd")
  (shell-case (format nil "(setenv \"PATH\" \"\")~%pwd") :contains (string-right-trim "/" *command-root*)))

(test-cases:deftest windows-tab-launch-preserves-argument-boundaries
  (test-cases:check-equal
   '("-w" "0" "new-tab" "--title" "CCLSH" "--startingDirectory"
     "C:\\Users\\A Person\\notes" "C:\\Programs\\CCLSH App\\cclsh.exe")
   (cclsh::terminal-windows-tab-arguments
    "C:\\Programs\\CCLSH App\\cclsh.exe" "C:\\Users\\A Person\\notes")))

(test-cases:deftest windows-next-and-previous-tab-arguments
  (test-cases:check-equal '("-w" "0" "focus-tab" "--next")
    (cclsh::terminal-windows-tab-arguments "shell.exe" "C:/" "ntab"))
  (test-cases:check-equal '("-w" "0" "focus-tab" "--previous")
    (cclsh::terminal-windows-tab-arguments "shell.exe" "C:/" "ptab")))

(test-cases:deftest windows-entry-basename-keeps-completions-relative
  (dolist (pair '(("C:\\Users\\tester\\.cache\\" ".cache")
                  ("C:\\Users\\tester\\notes.txt" "notes.txt")
                  ("\\\\server\\share\\folder name\\" "folder name")
                  ("C:/Users/tester/.cache/" ".cache")))
    (test-cases:check-equal (second pair)
      (cclsh::directory-entry-basename (first pair) t)))
  (test-cases:check-equal "literal\\name.txt"
    (cclsh::directory-entry-basename "/tmp/literal\\name.txt" nil))
  (test-cases:check-equal "C:/Users/tester/.cache/"
    (cclsh::completion--normalized-path "C:\\Users\\tester\\.cache\\" t)))

(test-cases:deftest completion-after-cd-uses-current-directory
  (fixture-file "moved completion/native-marker.txt" "fixture")
  (shell-case
   (format nil "(progn (setf (ccl:current-directory) (uiop:ensure-directory-pathname ~s)) (multiple-value-bind (start matches) (cclsh::complete-line ~s 13) (assert (= 3 start)) (assert (equal matches (list ~s)))) (values))"
           (concatenate 'string *command-root* "moved completion/")
           "ls ./native-m" "./native-marker.txt")
   :output ""))

(test-cases:deftest make-target-completion
  ;; Regression: "make browser-reb" TAB completed nothing, because external
  ;; commands completed only file names.  Targets come from the makefile and
  ;; the files it includes; -C and -f choose them; no makefile, file names.
  (fixture-file "make targets/makefile"
                (format nil "CC = cc~%FLAGS := -O2 # a: b~%all: chezweb~%~
                             .PHONY: all check~%check: all~%~Ccc -o x y~%~
                             %.o: %.c~%$(OUT): x~%include web/rules.inc~%"
                        #\Tab))
  (fixture-file "make targets/web/rules.inc" (format nil "browser-rebuild browser: check~%"))
  (fixture-file "make targets/sub/Makefile" (format nil "install:~%"))
  (fixture-file "make targets/other.mk" (format nil "deploy:~%"))
  (shell-case
   (format nil "(progn (setf (ccl:current-directory) (uiop:ensure-directory-pathname ~s)) ~
                (flet ((names (line) (nth-value 1 (cclsh::complete-line line (length line))))) ~
                  (assert (equal (names \"make browser-reb\") '(\"browser-rebuild\"))) ~
                  (assert (equal (names \"make \") '(\"all\" \"browser\" \"browser-rebuild\" \"check\"))) ~
                  (assert (equal (names \"make -C sub \") '(\"install\"))) ~
                  (assert (equal (names \"make -f other.mk d\") '(\"deploy\"))) ~
                  (assert (member \"other.mk\" (names \"make -f oth\") :test #'string=)) ~
                  (setf (ccl:current-directory) (uiop:ensure-directory-pathname ~s)) ~
                  (assert (equal (names \"make rul\") '(\"rules.inc\")))) ~
              (values))"
           (concatenate 'string *command-root* "make targets/")
           (concatenate 'string *command-root* "make targets/web/"))
   :output ""))

(test-cases:deftest history-load-skips-damage
  ;; Regression (tests/random-walk.lisp): one entry of the history file
  ;; that does not read -- ")" or "#." from a damaged write, an unclosed
  ;; "(", a byte that is not UTF-8 -- ended the loading, and every later
  ;; entry was lost at every start.  The damage is skipped to the end of its
  ;; line; the byte reads as U+FFFD.
  (let ((file (concatenate 'string *command-root* "cclsh/history")))
    (ensure-directories-exist file)
    (with-open-file (s file :direction :output :element-type '(unsigned-byte 8)
                            :if-exists :supersede :if-does-not-exist :create)
      (flet ((text (string) (write-sequence (sb-ext:string-to-octets string :external-format :utf-8) s)))
        (text (format nil "\"one\"~%))~%\"tw"))
        (write-byte 255 s)
        (text (format nil "o\"~%(1 2~%\"three\"~%#.(+ 1 2)~%\"four\"~%#<x>~%\"olá\"~%"))))
    (unwind-protect
         (shell-case
          "(progn (cclsh::history-load) (format t \"~{~a~^|~}\" (map 'list (lambda (e) (substitute #\\? (code-char #xfffd) e)) cclsh::*history*)) (values))"
          :output (nl "one|tw?o|three|four|olá"))
      (delete-file file))))

(test-cases:deftest history-suggestions-stay-in-their-folder
  ;; The grey suggestion offers only commands typed in the current folder:
  ;; make browser-rebuild, typed in one folder, is not suggested in another
  ;; (Eduardo, sbcl-sh-1.38).  The folder is kept in the history file and
  ;; survives a reload; an entry of an older file, without a folder, is
  ;; recalled but never suggested.
  (let ((file (concatenate 'string *command-root* "cclsh/history"))
        (a (concatenate 'string *command-root* "suggest a/"))
        (b (concatenate 'string *command-root* "suggest b/")))
    (ensure-directories-exist a)
    (ensure-directories-exist b)
    (unwind-protect
         (shell-case
          (format nil "(flet ((at (dir) (setf (ccl:current-directory) (uiop:ensure-directory-pathname dir))) ~
                              (sug (text) (cclsh::history-suggestion text cclsh::*history* (cclsh::history-directory)))) ~
                         (at ~s) (cclsh::history-append \"make browser-rebuild\") ~
                         (at ~s) (cclsh::history-append \"make pdf\") ~
                         (assert (null (sug \"make b\"))) ~
                         (assert (equal (sug \"make \") \"make pdf\")) ~
                         (at ~s) ~
                         (assert (equal (sug \"make \") \"make browser-rebuild\")) ~
                         (with-open-file (s (cclsh::history-file) :direction :output :if-exists :append) ~
                           (format s \"~~s~~%\" \"git status\")) ~
                         (cclsh::history-load) ~
                         (assert (equal (sug \"make \") \"make browser-rebuild\")) ~
                         (assert (null (sug \"git\"))) ~
                         (assert (find \"git status\" cclsh::*history* :test #'string=)) ~
                         (at ~s) ~
                         (assert (null (sug \"make b\"))) ~
                         (assert (equal (sug \"make \") \"make pdf\")) ~
                         (values))"
                  a b a b)
          :output "")
      (when (probe-file file) (delete-file file)))))

(test-cases:deftest history-folders-stored-once
  ;; sbcl-sh-1.39: every line of the history file naming the same folder
  ;; gives the same string, not a copy each: 10,000 lines of five folders
  ;; kept 10,000 strings, about 1.7 MB.
  (shell-case
   "(let ((seen nil)) (with-input-from-string (s (format nil \"~s ~s~%~s ~s~%~s ~s~%\" \"a\" \"/f\" \"b\" \"/g\" \"c\" \"/f\")) (cclsh::history--read-entries s (lambda (entry folder) (declare (ignore entry)) (push folder seen)))) (assert (equal seen '(\"/f\" \"/g\" \"/f\"))) (assert (eq (first seen) (third seen))) (values))"
   :output ""))

(test-cases:deftest bundled-tools-fallback-keeps-inherited-path
  (let* ((bundled (fixture-file "bundle tools/portable-probe"
                               (format nil "#!/bin/sh~%printf bundled~%") t))
         (provided (fixture-file "path tools/portable-probe"
                                (format nil "#!/bin/sh~%printf inherited~%") t))
         (bundle (namestring (uiop:pathname-directory-pathname bundled))))
    (shell-case
     (format nil "~s"
             `(progn
                (cclsh:setenv "PATH" "/missing-path-fixture")
                (assert (null (cclsh::path-search "portable-probe")))
                (let ((cclsh::*bundled-program-directory* ,bundle))
                  (assert (equal (cclsh::path-search "portable-probe") ,bundled))
                  (assert (member "portable-probe" (cclsh::shell-command-names)
                                  :test #'equal)))
                (assert (equal (cclsh:getenv "PATH") "/missing-path-fixture"))
                (values)))
     :output "")
    (shell-case
     (format nil "~s"
             `(progn
                (cclsh:setenv "PATH" ,(namestring (uiop:pathname-directory-pathname provided)))
                (let ((cclsh::*bundled-program-directory* ,bundle))
                  (assert (equal (cclsh::path-search "portable-probe") ,provided)))
                (values)))
     :output "")))

(test-cases:deftest lisp-relative-files-follow-cd
  (fixture-file "lisp cwd/sentinel.txt" "fixture")
  (let ((folder (concatenate 'string *command-root* "lisp cwd/")))
    (shell-case
     (format nil "~s"
             `(progn
                (cclsh:cd ,folder)
                (with-open-file (out "new-relative.txt" :direction :output
                                     :if-exists :supersede)
                  (write-line "created in the current folder" out))
                (assert (probe-file ,(concatenate 'string folder "new-relative.txt")))
                (values)))
     :output "")))

(test-cases:deftest windows-supplementary-arguments-encode-as-utf16
  (test-cases:check-equal '(97 231 227 111 32 946 32 21307 32 55357 56832)
    (map 'list #'char-code (ccl::windows-utf16-code-units "ação β 医 😀")))
  (test-cases:check-equal "plain argument" (ccl::windows-utf16-code-units "plain argument"))
  (test-cases:check-equal '(55296 56320 56319 57343)
    (map 'list #'char-code
         (ccl::windows-utf16-code-units
          (coerce (list (code-char #x10000) (code-char #x10ffff)) 'string)))))
