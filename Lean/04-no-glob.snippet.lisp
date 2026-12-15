;;; The Lisp side of 04-no-glob.lean.
;;; At the cclsh prompt, in this folder:
;;;   snippet 04-no-glob.snippet.lisp
;;; prints the same lines as
;;;   lean --run 04-no-glob.lean
;;; Then try other words and names:
;;;   (funcall *snippet* '("x?") '("why?"))

(let ((words '("*.txt" "n?tes" "a\\*b" "notes"
               "a\\"))
      (names '("my*file" "what?" "notes.txt")))
  (lambda (&optional (words words) (names names))
    (dolist (word words)
      (format t "~a  glob: ~:[no~;yes~]~%"
              word (glob-pattern-p word)))
    (dolist (name names)
      (let ((tab (completion--escape name)))
        (format t "~a  Tab: ~a  ~
                   glob: ~:[no~;yes~]~%"
                name tab (glob-pattern-p tab))))))
