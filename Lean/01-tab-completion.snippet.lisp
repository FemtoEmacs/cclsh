;;; The Lisp side of 01-tab-completion.lean.
;;; At the cclsh prompt, in this folder:
;;;   snippet 01-tab-completion.snippet.lisp
;;; prints the same lines as
;;;   lean --run 01-tab-completion.lean
;;; Then try other names with the closure:
;;;   (funcall *snippet* '("my*file"))

(let ((names (list "notes.txt"
                   "file with spaces.txt"
                   "a\\b" "~" "(x) & $y*?")))
  (lambda (&optional (names names))
    (dolist (name names)
      (let ((tab (completion--escape name)))
        (format t "~a  Tab: ~a  ~
                   escape-remove: ~a~%"
                name tab (escape-remove tab))))))
