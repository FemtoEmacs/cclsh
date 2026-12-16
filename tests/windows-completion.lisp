(in-package #:cclsh-user)

(let* ((root (uiop:ensure-directory-pathname
              (merge-pathnames "cclsh-completion-regression/"
                               (uiop:ensure-directory-pathname (getenv "TEMP")))))
       (old (ccl:current-directory)))
  (ensure-directories-exist (merge-pathnames ".cache/nested.txt" root))
  (ensure-directories-exist (merge-pathnames "cache folder/child.txt" root))
  (dolist (name '("native-marker.txt" ".cache/nested.txt" "cache folder/child.txt"))
    (with-open-file (out (merge-pathnames name root) :direction :output
                          :if-exists :supersede)
      (write-line "fixture" out)))
  (unwind-protect
       (progn
         (setf (ccl:current-directory) root)
         (flet ((check (prefix target)
                  (let ((line (concatenate 'string "ls " prefix)))
                    (multiple-value-bind (start matches displays)
                        (cclsh::complete-line line (length line))
                      (declare (ignore displays))
                      (assert (= 3 start))
                      (assert (= 1 (length matches)))
                      (let* ((completed (concatenate 'string (subseq line 0 start)
                                                      (first matches)))
                             (word (second (cclsh::command-line-words completed))))
                        (assert (equal (truename (merge-pathnames
                                                 (uiop:parse-native-namestring word) root))
                                       (truename (merge-pathnames target root)))))
                      (format t "PASS Windows completion ~s -> ~s~%" prefix (first matches))))))
           (check "./native-m" "native-marker.txt")
           (check ".ca" ".cache/")
           (check ".cache/n" ".cache/nested.txt")
           (check "cache" "cache folder/")
           (check "cache\\ folder/ch" "cache folder/child.txt")
           (let ((native (uiop:native-namestring root)))
             (check (concatenate 'string (cclsh::completion--escape native) "native-m")
                    "native-marker.txt")
             (check (concatenate 'string
                                 (cclsh::completion--escape
                                  (cclsh::completion--normalized-path native))
                                 "native-m")
                    "native-marker.txt"))))
    (setf (ccl:current-directory) old)))
