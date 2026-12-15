;;; The Lisp side of 02-hidden-files.lean.
;;; At the cclsh prompt, in this folder:
;;;   snippet 02-hidden-files.snippet.lisp
;;; prints the same lines as
;;;   lean --run 02-hidden-files.lean
;;; Then try other (pattern name) pairs:
;;;   (funcall *snippet* '(("*" ".emacs")))

(let ((pairs '(("*" ".profile")
               (".*" ".profile")
               ("?profile" ".profile")
               ("*.txt" "notes.txt")
               ("*.txt" "notes.lisp")
               ("n?tes.*" "notes.txt")
               ("*s*s*" "spaces")
               ("a\\*b" "a*b")
               ("a\\*b" "axb"))))
  (lambda (&optional (pairs pairs))
    (loop for (pattern name) in pairs
          for match = (glob-match-p pattern name)
          do (format t "~a  ~a  ~:[no~;yes~]~%"
                     pattern name match))))
