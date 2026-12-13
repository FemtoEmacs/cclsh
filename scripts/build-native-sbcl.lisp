(load (merge-pathnames "load-sbcl.lisp" *load-truename*))
(colorlisp::colorlisp--build-native-library
 (merge-pathnames "build/libcolorlisp-tree-sitter.so" cl-user::*cclsh-root*))
