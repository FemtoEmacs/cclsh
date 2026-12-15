;;; The Lisp side of 03-home-folder.lean.
;;; At the cclsh prompt, in this folder:
;;;   snippet 03-home-folder.snippet.lisp
;;; prints the same lines as
;;;   lean --run 03-home-folder.lean
;;; Then try other words and names:
;;;   (funcall *snippet* '("~/x") '("~x"))
;;; HOME is /home/ana while the closure runs,
;;; as in the Lean main, and restored after.

(let ((words '("~" "~/notes.txt" "~notes"
               "\\~" "a~b"))
      (names '("~" "~notes" "notes.txt")))
  (flet ((show (words names)
           (dolist (word words)
             (format t "~a  tilde-expand: ~a~%"
                     word (tilde-expand word)))
           (dolist (name names)
             (let ((tab (completion--escape
                         name)))
               (format t "~a  Tab: ~a  ~
                          tilde-expand: ~a~%"
                       name tab
                       (tilde-expand tab))))))
    (lambda (&optional (words words) (names names)
                       (home "/home/ana"))
      (let ((old (getenv "HOME")))
        (unwind-protect
             (progn (setenv "HOME" home)
                    (show words names))
          (if old
              (setenv "HOME" old)
              (unsetenv "HOME")))))))
