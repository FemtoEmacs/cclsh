# Running the CCLSH tests

From the repository, run:

```sh
make check
```

This builds the current shell and app, then runs all of these layers:

1. A real graphical terminal: shell startup, command/result ordering, Unicode,
   Ctrl-C, resizing, TAB completion and the four Lisp tab commands. macOS uses
   the native app; Linux uses its GTK/VTE app under Xvfb.
2. Exact-output tests against the saved executable, including a clean home,
   child signal dispositions, pipelines, arguments and execution status.
3. A real pseudoterminal: typing, Ctrl-C, Ctrl-Z, `jobs -l`, `bg`, `fg`,
   `disown`, foreground terminal input, resizing and EOF.
4. Portable installation into a path with spaces.
5. Lisp function-only completion regressions.
6. Named command regression tests in `commands.lisp`, run by SBCL. Each shell
   subprocess gets an isolated home and a 15-second deadline. The suite checks
   output, errors, status and side effects, and reports failures by test name.

All Lisp dependencies and the small test runner are included in the repository.
No Quicklisp download, Python, external editor or actual zoxide installation is
needed. The existing platform build prerequisites still apply. Linux graphical
checks also require `xvfb` and `xauth`.

## Command coverage

| Commands | Checks |
| --- | --- |
| `exit` | Explicit statuses and inherited previous status |
| `commands`, `help` | Catalogue, every manual section, command help and unknown topic |
| `export`, `unset`; Lisp `getenv`, `setenv`, `env` | Multiple bindings, empty values, Unicode, inheritance by children, removal, invalid names, NUL rejection and atomic failure |
| `cd` | Home, previous directory, spaces, missing directory, PWD/OLDPWD and hooks |
| `rehash` | Cache clearing |
| `jobs`, `bg`, `fg`, `disown` | Missing jobs, invalid selectors/options, real stop/resume, foregrounding and removal |
| `tab`, `xtab`, `ntab`, `ptab` | Real graphical sessions, isolation, switching, closing, and rejection outside the app |
| `zoxide-setup`, `z`, `zi` | Missing dependency, repeat setup and navigation using a local executable fixture |
| `edit` | Invalid definitions and the existing SBCL source-retrieval limitation |

The builtin coverage gate discovers command objects in the shell and fails if
any has no registered test group. A new builtin therefore requires a test.
`edit` currently has no successful SBCL source-editing path: its compatibility
backend returns no source notes. The test output announces this limitation.

Additional tests cover `run`, `cmd`, `seq`, `all`, `any`, `pipe`, `capture`,
custom commands, redirects and append/error redirects, globbing, quotes, empty
arguments, Unicode, script arguments, startup options and malformed input.
Deterministic loops check argument round trips, exit-status composition,
pipeline backpressure up to 256 KiB and the job continuation generation guard.
External programs installed by users are outside the builtin catalogue; their
invocation is tested using small system programs and local fixtures.

The older `tests/check.lisp` and `tests/integration.lisp` are inherited CCL
suites. They are not the SBCL runner and are not invoked by `make check`.

## Reproduce a bug search against another executable

To run the named command suite against an older CCLSH executable:

```sh
CCLSH_SAFE=1 CCLSH_TEST_BINARY=/absolute/path/to/older/cclsh \
  sbcl --noinform --no-userinit --no-sysinit --script tests/run-commands.lisp
```

The executable must match the host architecture and have its native syntax
library installed. This diagnostic command runs the command suite only;
`make check` remains the required complete verification after every change.
A failing test returns a nonzero process status. The runner continues with the
remaining named tests so one bug does not hide unrelated failures.

See [the bug-search report](reports/command-suite.md) for confirmed findings.
