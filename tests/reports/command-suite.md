# Command-suite bug search

The expanded suite was developed against CCLSH 2.1.0-sbcl.2.
Run it with `make check`; see [the instructions](../COMMAND-TESTS.md).

## Confirmed defects and local fixes

1. **Environment strings were truncated at NUL.** A name such as `A<NUL>B`
   changed `A`, and a value `a<NUL>b` became `a`. `getenv` and `unset` also
   accepted a NUL-suffixed name. The SBCL backend now rejects these inputs
   before accessing or changing the environment. Tests check failed updates
   leave the original binding intact.
2. **External arguments were truncated at NUL.** Calling `printf` with
   `a<NUL>b` printed `a` and returned success. The foreign-string boundary
   now rejects embedded NUL bytes in process arguments.
3. **Stopped jobs could hang on resume.** The real-terminal test reproduced
   `sleep`, Ctrl-Z, `jobs -l`, `bg` hanging before the next prompt. The SBCL
   monitor did not request continued events, and Darwin uses different wait
   flags and continued-status encoding from Linux. The backend now handles
   those differences. A successful SIGCONT also acknowledges continuation
   through a generation guard, which preserves a newer stop or exit event.
   Initial foreground startup no longer sends an unsolicited SIGCONT; a
   startup stop caused by terminal I/O is resumed after handoff. Tests exercise
   `bg`, `fg`, Ctrl-C, `disown` and foreground `cat` input in a real PTY.
4. **An unfinished shell quote executed in command mode.** For example,
   `cclsh -c "printf 'unterminated"` printed `unterminated` and succeeded.
   Dispatch now rejects an unclosed quote or trailing escape. Interactive
   input continues to use the existing continuation prompt.

The first test runs failed on these cases. The fixes retain named regressions
and are checked by the same `make check` entry point.

## Existing unsupported command path

`edit` cannot retrieve function source under SBCL: `find-definition-sources`
returns NIL and `record-source-file` discards registration. A newly defined
function therefore produces “no recorded source is available”. This remains
an explicit limitation, announced in the test output; it is not reported as a
successful editing test. Implementing SBCL source recording is separate work.

## Behaviours checked against the implementation

Unknown startup flags are deliberately ignored for login-shell compatibility.
An unmatched glob is retained literally. These behaviours are tested as
implemented, rather than reported as defects.

## Recorded local results

- Fixed working tree: complete `make check` passed, including graphical tests,
  the extended PTY job-control test and 36 named command groups / 327 assertions.
- Installed, unmodified 2.1.0-sbcl.2 executable: the same named suite reported
  36 groups, 29 passed and 7 failed. The failing groups were invalid environment
  names, NUL values, malformed shell syntax, NUL process arguments, NUL lookup /
  removal, atomic rejection of environment changes and incomplete shell forms.
- The stopped-job hang was reproduced separately by the real PTY regression.

The `edit` source limitation is printed explicitly and remains unfixed.

## sbcl-sh-1.0 update

The public `edit` command now opens files in Chezweb, terminal Emacs or Neovim.
It no longer depends on SBCL definition-source recording. The suite tests the
editor priority and arguments with local executable fixtures.
