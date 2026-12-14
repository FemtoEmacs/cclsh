# Command-suite bug search

The expanded suite was developed against CCLSH 2.1.0-sbcl.2. Run it with
`make check`; see [the instructions](../COMMAND-TESTS.md).

## Confirmed defects and local fixes

1. **Environment strings were truncated at NUL.** A name such as
   `A<NUL>B` changed `A`, and a value `a<NUL>b` became `a`. `getenv` and
   `unset` also accepted a NUL-suffixed name. The SBCL backend now
   rejects these inputs before accessing or changing the environment.
   Tests check failed updates leave the original binding intact.
2. **External arguments were truncated at NUL.** Calling `printf` with
   `a<NUL>b` printed `a` and returned success. The foreign-string
   boundary now rejects embedded NUL bytes in process arguments.
3. **Stopped jobs could hang on resume.** The real-terminal test
   reproduced `sleep`, Ctrl-Z, `jobs -l`, `bg` hanging before the next
   prompt. The SBCL monitor did not request continued events, and Darwin
   uses different wait flags and continued-status encoding from Linux.
   The backend now handles those differences. A successful SIGCONT also
   acknowledges continuation through a generation guard, which preserves
   a newer stop or exit event. Initial foreground startup no longer
   sends an unsolicited SIGCONT; a startup stop caused by terminal I/O
   is resumed after handoff. Tests exercise `bg`, `fg`, Ctrl-C, `disown`
   and foreground `cat` input in a real PTY.
4. **An unfinished shell quote executed in command mode.** For example,
   `cclsh -c "printf 'unterminated"` printed `unterminated` and
   succeeded. Dispatch now rejects an unclosed quote or trailing escape.
   Interactive input continues to use the existing continuation prompt.

The first test runs failed on these cases. The fixes retain named
regressions and are checked by the same `make check` entry point.

## Existing unsupported command path

`edit` cannot retrieve function source under SBCL:
`find-definition-sources` returns NIL and `record-source-file` discards
registration. A newly defined function therefore produces “no recorded
source is available”. This remains an explicit limitation, announced in
the test output; it is not reported as a successful editing test.
Implementing SBCL source recording is separate work.

## Behaviours checked against the implementation

Unknown startup flags are deliberately ignored for login-shell
compatibility. An unmatched glob is retained literally. These behaviours
are tested as implemented, rather than reported as defects.

## Recorded local results

- Fixed working tree: complete `make check` passed, including graphical
  tests, the extended PTY job-control test and 36 named command groups /
  327 assertions.
- Installed, unmodified 2.1.0-sbcl.2 executable: the same named suite
  reported 36 groups, 29 passed and 7 failed. The failing groups were
  invalid environment names, NUL values, malformed shell syntax, NUL
  process arguments, NUL lookup / removal, atomic rejection of
  environment changes and incomplete shell forms.
- The stopped-job hang was reproduced separately by the real PTY
  regression.

The `edit` source limitation is printed explicitly and remains unfixed.

## sbcl-sh-1.0 update

The public `edit` command now opens files in Chezweb, terminal Emacs or
Neovim. It no longer depends on SBCL definition-source recording. The
suite tests the editor priority and arguments with local executable
fixtures.

## Second bug search (after sbcl-sh-1.1)

The suite grew to 56 named groups / 489 assertions, plus new PTY steps.
Against the unmodified sbcl-sh-1.1 executable 17 groups fail; with the
fixes all pass.

Confirmed defects, each with a named regression:

1. **`(break)` and `invoke-debugger` killed the shell**, in every mode,
   with an SBCL backtrace; the CCL `*break-hook*` has no SBCL
   equivalent. A dispatched line and each builtin pipeline stage now
   trap debugger entry, report the condition and continue with status 1.
2. **`exit abc` exited 0 and `exit 12abc` exited 12.** A non-integer
   status is now refused with status 2 and the shell keeps running.
3. **`(form) &` evaluated the form, then failed on the variable `&`.** A
   trailing `&` after Lisp is now rejected before evaluation.
4. **`cclsh -c` joined lines.** `cclsh -c $'echo a\necho b'` printed `a
   echo b`. A -c string now runs line by line, like a script.
5. **Scripts read their own text as standard input.** `(read-line)` in a
   script consumed the next script line. Scripts and -c strings now
   leave `*standard-input*` as the process input.
6. **Children inherited SIGPIPE ignored**, so `(pipe (yes) (head "-1"))`
   printed `yes: standard output: Broken pipe`. SIGPIPE is now reset to
   its default in children (the CCL backend already did this).
7. **An executable file without `#!` failed** with `Cannot spawn ...:
   errno 8`. It now runs under /bin/sh, as in POSIX shells, and spawn
   errors carry libc's message and status 126.
8. **A non-executable file reported "command not found" (127).** It now
   reports `permission denied` with status 126.
9. **Incomplete Lisp at end of a script or -c string** reported `end of
   file on #<dynamic-extent STRING-INPUT-STREAM ...>`; it now reports
   `incomplete Lisp form`. Ctrl-C during Lisp evaluation now reports
   `interrupted` and status 130 instead of a machine address.

Missing commands added: `kill` (job specs, signals by name or number,
`-l`), `wait`, `pushd`/`popd`/`dirs`, `type`, `source`/`.`, `history`,
`umask`, and the `$?` and `$$` variables. `type`, `source`, `history`
and `umask` are registered command names backed by internal symbols, so
they neither collide with `CL:TYPE` nor turn common local variable names
into special variables.

Deliberately unchanged: on exit, even in -c and script mode, cclsh still
hangs up its jobs (an inherited design tested by the CCL integration
suite); use `wait` to let background work finish. `umask` is refused in
shared GUI terminal sessions, whose children are started by the terminal
process.
