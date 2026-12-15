# Running the CCLSH tests

From the repository, run:

```sh
make check
```

This builds the current shell and app, then runs all of these layers:

1. A real graphical terminal: shell startup, command/result ordering,
   Unicode, Ctrl-C, resizing, TAB completion and the four Lisp tab
   commands. macOS uses the native app; Linux uses its GTK/VTE app under
   Xvfb.
2. Exact-output tests against the saved executable, including a clean
   home, child signal dispositions, pipelines, arguments and execution
   status.
3. A real pseudoterminal: typing, Ctrl-C, Ctrl-Z, `jobs -l`, `bg`, `fg`,
   `disown`, `(break)`, `kill` of a stopped job, Ctrl-C during `wait`,
   foreground terminal input, resizing and EOF.
4. Portable installation into a path with spaces.
5. Lisp function-only completion regressions.
6. Named command regression tests in `commands.lisp`, run by SBCL. Each
   shell subprocess gets an isolated home and a 15-second deadline. The
   suite checks output, errors, status and side effects, and reports
   failures by test name.

All Lisp dependencies and the small test runner are included in the
repository. No Quicklisp download, Python, external editor or actual
zoxide installation is needed. The existing platform build prerequisites
still apply. Linux graphical checks also require `xvfb` and `xauth`.

## Command coverage

```lisp
((commands checks)
 ("exit" "Explicit and inherited status, wrap-around, invalid integers")
 ("commands, help" "Catalogue, every section, command help, unknown topic")
 ("export, unset; getenv, setenv, env"
  "Multiple bindings, empty and Unicode values, child inheritance,
   removal, invalid names, NUL rejection and atomic failure")
 ("cd" "Home, previous directory, spaces, missing path, PWD/OLDPWD, hooks")
 ("rehash" "Cache clearing")
 ("jobs, bg, fg, disown"
  "Missing jobs, invalid selectors, real stop/resume and removal")
 ("kill"
  "Job specs, pids, signals, -s, -l, errors, stopped jobs, kill -CONT")
 ("wait" "All jobs, job or pid, exit/signal status, unknown jobs, Ctrl-C")
 ("pushd, popd, dirs"
  "Push, swap, pop, -v, -c, empty stack, missing directory, Lisp calls")
 ("type" "Builtins, PATH programs, Lisp functions/macros, errors, help")
 ("source, ." "Persistent cd/export/definitions, argv, status, missing file")
 ("snippet"
  "cclsh package, no echoed values, closure kept and called, inherited
   environment, errors, missing file")
 ("history" "Empty history, all entries, last N, invalid count")
 ("umask" "Show, set, child inheritance, invalid modes")
 ("tab, xtab, ntab, ptab"
  "Real graphical sessions, isolation, switch/close, reject outside app")
 ("zoxide-setup, z, zi" "Missing dependency, repeat setup, fixture queries")
 ("edit" "Chezweb/Emacs/Neovim priority, argv, status, installation advice")
 ("backdoor, backdoor-replay"
  "Folder creation and modes, settings file, entries and statuses,
   comments skipped, (break) recorded, truncation, environment option,
   malformed settings, replay match and mismatch, missing recording"))
```

The builtin coverage gate discovers command objects in the shell and
fails if any has no registered test group. A new builtin therefore
requires a test. `edit` opens files in an external editor, selected in
Chezweb, Emacs, Neovim order.

Additional tests cover `run`, `cmd`, `seq`, `all`, `any`, `pipe`,
`capture`, custom commands, redirects and append/error redirects,
globbing, quotes, empty arguments, Unicode, script arguments, startup
options and malformed input. Deterministic loops check argument round
trips, exit-status composition, pipeline backpressure up to 256 KiB and
the job continuation generation guard. Named regressions cover `exit`
arguments, `(break)` at top level and in pipeline stages, `&` after a
Lisp form, multi-line `-c` strings, script standard input, incomplete
Lisp at end of input, SIGPIPE in children, executables without `#!`,
non-executable paths and `$?`/`$$`. External programs installed by users
are outside the builtin catalogue; their invocation is tested using
small system programs and local fixtures.

The older `tests/check.lisp` and `tests/integration.lisp` are inherited
CCL suites. They are not the SBCL runner and are not invoked by `make
check`.

## Reproduce a bug search against another executable

To run the named command suite against an older CCLSH executable:

```sh
CCLSH_SAFE=1 CCLSH_TEST_BINARY=/absolute/path/to/older/cclsh \
  sbcl --noinform --no-userinit --no-sysinit --script tests/run-commands.lisp
```

The executable must match the host architecture and have its native
syntax library installed. This diagnostic command runs the command suite
only; `make check` remains the required complete verification after
every change. A failing test returns a nonzero process status. The
runner continues with the remaining named tests so one bug does not hide
unrelated failures.

See [the bug-search report](reports/command-suite.md) for confirmed
findings.

Configured startup is tested as well as safe mode. The PTY regression
imports zsh/bash's PATH, checks terminal foreground ownership, then
exercises typing and job control. A separate Mac graphical test enables
`.cclshrc` in a disposable home and checks input and tabs.
