# sbcl-sh-1.28

- Run pipelines at the shell prompt with a spaced pipe, such as
  `ls | grep lisp`. Lisp expressions continue to support `(pipe ...)`.
- Preserve the builder's Lean path during macOS installation and clean
  up old root-owned build files during a default privileged uninstall.
- The Windows ZIP extracts to a single versioned folder. The README and
  built-in help explain launching applications and removing directories
  from CCLSH on Windows.
