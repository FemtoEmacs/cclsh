;;; Demanding test suite for a person at the keyboard.
;;;
;;; Run it inside an interactive cclsh, from this folder:
;;;
;;;   cd ~/cclsh/demanding
;;;   source start.sh.lisp
;;;
;;; It rebuilds the sandbox/ fixtures, loads cases.lisp and defines the
;;; commands (start) (pass) (fail ...) (skip ...) (next) (back) (again)
;;; (goto ...) (cases) (summary), the function (sandbox) and the variable
;;; *sandbox*, so that cd (*sandbox*) enters the fixtures. Verdicts go to
;;; results/.
;;; With the backdoor on, every case marker and verdict also lands in the
;;; backdoor recording, between the lines typed for that case.

(progn
  (defparameter *demanding-root*
    (let ((here (namestring (cclsh::current-directory))))
      (unless (probe-file (merge-pathnames "cases.lisp" here))
        (error "cd into the demanding folder first, then source start.sh.lisp"))
      here))
  (defparameter *demanding-cases*
    (with-open-file (stream (merge-pathnames "cases.lisp" *demanding-root*)
                            :external-format :utf-8)
      (with-standard-io-syntax
        (let ((*read-eval* nil))
          (coerce (read stream) 'vector)))))
  (defparameter *sandbox* (concatenate 'string *demanding-root* "sandbox/"))
  (defparameter *demanding-index* 0)
  (defparameter *demanding-verdicts* (make-hash-table :test #'equal))
  (defparameter *demanding-results-file* nil)
  (values))

(progn
  (defun sandbox (&optional (name ""))
    "The sandbox folder of the demanding suite, or NAME inside it."
    (concatenate 'string *sandbox* name))

  (defun demanding--write-file (name text &optional (mode #o644))
    (let ((path (sandbox name)))
      (ensure-directories-exist path)
      (with-open-file (stream path :direction :output :if-exists :supersede
                                   :external-format :utf-8)
        (write-string text stream))
      (cclsh::path-set-mode path mode)
      path))

  (defun demanding--make-sandbox ()
    (dolist (directory '("dir one/" "deep/a/b/c/"))
      (ensure-directories-exist (sandbox directory)))
    (demanding--write-file "file with spaces.txt" (format nil "spaces ok~%"))
    (demanding--write-file "ação.txt" (format nil "acentos ok~%"))
    (demanding--write-file "日本語.txt" (format nil "nihongo ok~%"))
    (demanding--write-file "data.txt" (format nil "data ok~%"))
    (demanding--write-file "big.txt"
                           (with-output-to-string (out)
                             (loop for line from 1 to 2000
                                   do (format out "line ~d of big.txt~%" line))))
    (demanding--write-file "slow.sh"
                           (format nil "#!/bin/sh~%i=1~%while [ $i -le 60 ]; do~%  echo \"tick $i\"~%  i=$((i+1))~%  sleep 1~%done~%")
                           #o755)
    (demanding--write-file "reader.sh"
                           (format nil "#!/bin/sh~%printf 'type something: '~%read line~%echo \"you typed: $line\"~%")
                           #o755)
    (demanding--write-file "colors.sh"
                           (format nil "#!/bin/sh~%printf '\\033[31mred\\033[0m \\033[32mgreen\\033[0m \\033[34mblue\\033[0m\\n'~%")
                           #o755)
    (demanding--write-file "noshebang" (format nil "echo ran by sh~%") #o755)
    (demanding--write-file "notexec.sh" (format nil "echo must not run~%") #o644)
    (demanding--write-file "setvars.sh.lisp"
                           (format nil "export DEMO_VAR=yes~%cd deep~%(progn (defun demo-double (x) (* 2 x)) (values))~%"))
    (sandbox))

  (defun demanding--timestamp ()
    (multiple-value-bind (second minute hour day month year)
        (decode-universal-time (get-universal-time))
      (format nil "~4,'0d-~2,'0d-~2,'0dT~2,'0d:~2,'0d:~2,'0d"
              year month day hour minute second)))

  (defun demanding--recording ()
    (and cclsh::*backdoor*
         (cclsh::backdoor-recording-path cclsh::*backdoor*)))

  (defun demanding--results-file ()
    (or *demanding-results-file*
        (let ((path (format nil "~aresults/results-~a.sexp" *demanding-root*
                            (remove #\: (demanding--timestamp)))))
          (ensure-directories-exist path)
          (with-open-file (stream path :direction :output :if-exists :append
                                       :if-does-not-exist :create
                                       :external-format :utf-8)
            (with-standard-io-syntax
              (let ((*print-readably* nil))
                (prin1 (list :demanding-session (demanding--timestamp)
                             :cclsh-version cclsh:*cclsh-version*
                             :lisp (lisp-implementation-version)
                             :os (software-type)
                             :term (getenv "TERM")
                             :term-program (getenv "TERM_PROGRAM"))
                       stream)))
            (terpri stream))
          (setf *demanding-results-file* path))))

  (defun demanding--case ()
    (aref *demanding-cases* *demanding-index*))

  (defun demanding--show ()
    (let ((case (demanding--case)))
      (fresh-line)
      (format t "~%=== ~a  ~a  [~a]~:[~;  (CCLSH app only)~] ===~%"
              (getf case :id) (getf case :title) (getf case :area)
              (eq (getf case :where) :app))
      (format t "Case ~d of ~d~%~%Do:~%" (1+ *demanding-index*)
              (length *demanding-cases*))
      (loop for step in (getf case :do)
            for number from 1
            do (format t "  ~d. ~a~%" number step))
      (format t "~%Expect:~%")
      (dolist (line (getf case :expect))
        (format t "  - ~a~%" line))
      (format t "~%Then type (pass), (fail \"what you saw\") or (skip \"why\").~%")
      (unless (demanding--recording)
        (format t "~%Note: the backdoor is off; type (backdoor) to record.~%"))
      (force-output)
      (values)))

  (defun demanding--record (verdict note)
    (let* ((case  (demanding--case))
           (id    (getf case :id))
           (entry (list :case id :verdict verdict :note (or note "")
                        :time (demanding--timestamp)
                        :recording (demanding--recording))))
      (setf (gethash id *demanding-verdicts*) entry)
      (with-open-file (stream (demanding--results-file) :direction :output
                                                        :if-exists :append
                                                        :external-format :utf-8)
        (with-standard-io-syntax
          (let ((*print-readably* nil))
            (prin1 entry stream)))
        (terpri stream))
      (format t "~a: ~(~a~)~@[ - ~a~]~%" id verdict note)
      (if (< (1+ *demanding-index*) (length *demanding-cases*))
          (progn (incf *demanding-index*) (demanding--show))
          (progn (format t "That was the last case. Type (summary).~%")
                 (values)))))

  (defun start ()
    "Show the first case."
    (setf *demanding-index* 0)
    (demanding--show))

  (defun pass ()
    "The current case behaved as expected."
    (demanding--record :pass nil))

  (defun fail (&optional (note "") &rest more)
    "The current case did not behave as expected; NOTE says what you saw."
    (demanding--record :fail (format nil "~a~{ ~a~}" note more)))

  (defun skip (&optional (note "") &rest more)
    "The current case could not be tried; NOTE says why."
    (demanding--record :skip (format nil "~a~{ ~a~}" note more)))

  (defun again ()
    "Show the current case again."
    (demanding--show))

  (defun next ()
    "Go to the next case without a verdict."
    (when (< (1+ *demanding-index*) (length *demanding-cases*))
      (incf *demanding-index*))
    (demanding--show))

  (defun back ()
    "Go to the previous case."
    (when (plusp *demanding-index*)
      (decf *demanding-index*))
    (demanding--show))

  (defun goto (id)
    "Go to the case named ID, such as \"J03\"."
    (let ((position (position (string-upcase (princ-to-string id))
                              *demanding-cases*
                              :key (lambda (case) (getf case :id))
                              :test #'string=)))
      (if position
          (progn (setf *demanding-index* position) (demanding--show))
          (progn (format t "No case ~a; type (cases) for the list.~%" id)
                 (values)))))

  (defun cases ()
    "List every case with its verdict so far."
    (loop for case across *demanding-cases*
          for verdict = (gethash (getf case :id) *demanding-verdicts*)
          do (format t "~a ~6a ~a~%" (getf case :id)
                     (if verdict (string-downcase (getf verdict :verdict)) "-")
                     (getf case :title)))
    (values))

  (defun summary ()
    "Count the verdicts, list the failures and save the summary."
    (let ((counts (list :pass 0 :fail 0 :skip 0))
          (failures nil)
          (missing nil))
      (loop for case across *demanding-cases*
            for id = (getf case :id)
            for verdict = (gethash id *demanding-verdicts*)
            do (cond ((null verdict) (push id missing))
                     (t (incf (getf counts (getf verdict :verdict)))
                        (when (eq (getf verdict :verdict) :fail)
                          (push (list id (getf verdict :note)) failures)))))
      (let ((summary (list :summary (demanding--timestamp)
                           :pass (getf counts :pass)
                           :fail (getf counts :fail)
                           :skip (getf counts :skip)
                           :not-tried (reverse missing)
                           :failures (reverse failures)
                           :recording (demanding--recording))))
        (with-open-file (stream (demanding--results-file) :direction :output
                                                          :if-exists :append
                                                          :external-format :utf-8)
          (with-standard-io-syntax
            (let ((*print-readably* nil))
              (prin1 summary stream)))
          (terpri stream))
        (format t "~&pass ~d, fail ~d, skip ~d, not tried ~d~%"
                (getf counts :pass) (getf counts :fail) (getf counts :skip)
                (length missing))
        (dolist (failure (reverse failures))
          (format t "  ~a: ~a~%" (first failure) (second failure)))
        (format t "Results: ~a~%" (demanding--results-file))
        (when (demanding--recording)
          (format t "Recording: ~a~%" (demanding--recording)))
        (values))))

  (demanding--make-sandbox)
  (format t "Demanding suite: ~d cases. Sandbox: ~a~%"
          (length *demanding-cases*) (sandbox))
  (format t "Type (start) to begin; (cases) lists them, (goto \"J03\") jumps.~%")
  (unless (demanding--recording)
    (format t "The backdoor is off: the first case turns it on.~%"))
  (values))
