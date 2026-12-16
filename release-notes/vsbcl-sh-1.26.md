# sbcl-sh-1.26

- Windows includes a checksum-pinned Microsoft coreutils bundle, with
  rm, cp, mv, mkdir, rmdir, cat, grep, head, tail, wc and other basic tools.
  End users need no additional installation or PATH configuration.
- Missing commands fall back to bundled tools without changing PATH.
  Windows ls, dir and pwd use the bundled versions for full option support;
  their Lisp implementations remain available when no bundle is present.
- Native launchers preserve Unicode arguments, spaces, quotes, pipes and
  child exit statuses. A job object closes utility children with a launcher.
- Tests cover isolated copy/move/delete operations, wildcard removal,
  recursive removal, missing-file errors, argument quoting and pipelines.
- ZIP, extracted folder and runtime version all identify version 1.26.
