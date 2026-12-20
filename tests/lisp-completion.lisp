(in-package #:cclsh-user)

(let ((*package* (find-package :cclsh-user)))
  (let ((names (cclsh::completion--symbols "n")))
    (assert (member "ntab" names :test #'string=))
    (assert (not (member "nil" names :test #'string=)))
    (dolist (name names)
      (let ((symbol (find-symbol (string-upcase name) *package*)))
        (assert (and symbol (fboundp symbol)
                     (not (macro-function symbol))
                     (not (special-operator-p symbol)))))))
  (assert (null (cclsh::completion--symbols ":n")))
  (assert (null (cclsh::completion--symbols "if")))
  (assert (null (cclsh::completion--symbols "when")))
  (dolist (text '("(print \"nta" "(+ 1 ; nta" "(#| nta" "(#\\nta"))
    (assert (null (nth-value 1 (cclsh::complete-line text (length text))))))
  (multiple-value-bind (start names) (cclsh::complete-line "(nta)" 4)
    (assert (= start 1))
    (assert (equal names '("ntab")))
    (let ((result (concatenate 'string "(" (cclsh::line-editor--accept-completion (first names) t) ")")))
      (assert (string= result "(ntab)"))
      (assert (equal (read-from-string result) '(ntab)))))
  (assert (string= (cclsh::line-editor--accept-completion "echo") "echo "))
  (assert (string= (cclsh::line-editor--accept-completion "folder/") "folder/")))

(let* ((package (make-package (gensym "COMPLETION-") :use '(#:cl)))
       (*package* package)
       (function (intern "FIXTURE-FUNCTION" package))
       (variable (intern "FIXTURE-VARIABLE" package))
       (macro (intern "FIXTURE-MACRO" package)))
  (unwind-protect
       (progn
         (setf (symbol-function function) (lambda () 42)
               (symbol-value variable) 42
               (macro-function macro) (lambda (form environment) (declare (ignore form environment)) 42))
         (assert (equal (cclsh::completion--symbols "fixture-") '("fixture-function")))
         (assert (member "car" (cclsh::completion--symbols "car") :test #'string=))
         (shadow "CAR" package)
         (assert (not (member "car" (cclsh::completion--symbols "car") :test #'string=))))
    (delete-package package)))
(format t "PASS: Lisp completion offers accessible functions only and preserves reader syntax~%")

;;; Named regressions for the line editor's completion and suggestions.
(flet ((edit (keys &rest arguments)
         (with-input-from-string (in keys)
           (apply #'clinedi:edit-line "> "
                  :input-stream in
                  :output-stream (make-broadcast-stream)
                  :terminal-size-function (lambda () (values 24 80))
                  :raw-mode-function (lambda () t)
                  :restore-function (lambda () nil)
                  :bracketed-paste-p nil
                  arguments)))
       (esc (string) (concatenate 'string (string (code-char 27)) string)))
  ;; Regression tab-inside-word-keeps-tail: Tab with the cursor inside
  ;; a word left the word's old tail after the candidate.
  (let ((line (edit (concatenate 'string
                                 "echo 02-satei-diff.snippet.lisp"
                                 (apply #'concatenate 'string
                                        (loop repeat 19 collect (esc "[D")))
                                 (string #\Tab) (string #\Newline))
                    :completion-function
                    (lambda (text cursor)
                      (let ((start (1+ (position #\Space text :end cursor
                                                 :from-end t))))
                        (values start
                                (remove-if-not
                                 (lambda (name)
                                   (string= (subseq text start cursor) name
                                            :end2 (min (length name)
                                                       (- cursor start))))
                                 '("02-satei-diff.big-O.lean"
                                   "02-satei-diff.lean")))))
                    :common-prefix-function
                    (lambda (names) (declare (ignore names)) "")
                    :completion-accept-function
                    (lambda (name) (concatenate 'string name " ")))))
    (assert (string= line "echo 02-satei-diff.big-O.lean ")))
  ;; Regression right-accepts-whole-suggestion: Right took the whole gray
  ;; suggestion; it now takes one character, and Tab or End take it all.
  (flet ((suggest (text history)
           (declare (ignore history))
           (let ((full "snippet 03-satei-accum.snippet.lisp"))
             (and (< (length text) (length full))
                  (string= text full :end2 (length text))
                  full))))
    (assert (string= (edit (format nil "sn~a~a~%" (esc "[C") (esc "[C"))
                           :suggestion-function #'suggest)
                     "snip"))
    (assert (string= (edit (format nil "sn~c~%" #\Tab)
                           :suggestion-function #'suggest)
                     "snippet 03-satei-accum.snippet.lisp"))
    (assert (string= (edit (format nil "sn~a~%" (esc "[F"))
                           :suggestion-function #'suggest)
                     "snippet 03-satei-accum.snippet.lisp"))
    ;; Regression erase-restores-suggestion: after Backspace or C-k the
    ;; gray suggestion showed the erased text again, so nothing seemed
    ;; erased. Right now finds no suggestion to take.
    (assert (string= (edit (format nil "snip~c~a~%" #\Rubout (esc "[C"))
                           :suggestion-function #'suggest)
                     "sni"))
    (assert (string= (edit (format nil "snippet 03~a~a~c~a~%"
                                   (esc "[D") (esc "[D") (code-char 11)
                                   (esc "[C"))
                           :suggestion-function #'suggest)
                     "snippet "))))
(format t "PASS: Erasing hides the suggestion~%")
(format t "PASS: Tab inside a word replaces its tail; Right takes one suggestion character, Tab and End all~%")
