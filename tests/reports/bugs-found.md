# Bugs found by the larger test suite

This report covers the second bug search, made after sbcl-sh-1.1 (git
838f1c9). It lists the defects found, how each was fixed, the commands
that were added, and the behaviours that were checked and left as they
are. [command-suite.md](command-suite.md) has the first search (NUL
truncation, stopped jobs hanging on `bg`, unfinished quotes).

## Results

```lisp
((suite                         groups  assertions  failed)
 ("unmodified sbcl-sh-1.1"          56         381      17)
 ("fixed working tree"              56         489       0))
```

The command suite was run with `CCLSH_TEST_BINARY=... sbcl --script
tests/run-commands.lisp`, as [COMMAND-TESTS.md](../COMMAND-TESTS.md)
explains. On the fixed tree, `tests/standalone.sh`,
`build/standalone-pty`, `tests/desktop-installer.sh` and
`tests/lisp-completion.lisp` also pass (Linux, SBCL 2.6.11). The
graphical check (`check-app`) still has to pass on macOS with `make
check`.

## Confirmed defects

Each defect has a named regression in `tests/commands.lisp`. Interactive
ones are also checked in `tests/standalone-pty.c`.

### 1. `(break)` killed the shell

- **Seen:** `(break)` or `(invoke-debugger c)` printed an SBCL
  backtrace, then "unhandled condition in --disable-debugger mode,
  quitting". This happened in every mode, including the interactive
  shell. The same happened inside a `(:lisp ...)` pipeline stage.
- **Cause:** the standard requires `break` to bypass `*debugger-hook*`,
  so only `sb-ext:*invoke-debugger-hook*` runs, and it still held the
  `--disable-debugger` value, which quits. The CCL code used
  `*break-hook*`, which the SBCL compatibility layer defines as a dummy
  variable.
- **Fix:** `dispatch-line` binds both hooks around every line. The hook
  prints the condition and returns status 1. `pipeline--invoke-builtin`
  binds them in each stage thread, turning debugger entry into an
  ordinary stage error.
- **Tests:** `break-reports-instead-of-quitting`; PTY: `(break)`, then
  the shell is still alive.

### 2. `exit` accepted any argument

- **Seen:** `exit abc` exited with 0; `exit 12abc` exited with 12.
- **Fix:** the argument must be a whole integer; codes wrap modulo 256.
  Anything else prints "numeric argument required", returns 2, and the
  shell keeps running.
- **Test:** `exit-rejects-non-integer-status`.

### 3. `&` after a Lisp form ran the form

- **Seen:** `(write-line "x") &` printed `x`, then failed with "The
  variable & is unbound". The manual says `&` reports an error for Lisp.
- **Fix:** a final standalone `&` token is detected before evaluation,
  by reading the line with `*read-suppress*`. A `&` inside a string or a
  comment does not count.
- **Test:** `lisp-background-rejected-before-evaluation`.

### 4. `cclsh -c` joined its lines

- **Seen:** `cclsh -c $'echo a\necho b'` printed `a echo b`.
- **Fix:** a `-c` string is read line by line, like a script. A Lisp
  form may still span several lines, and `exit` stops the rest.
- **Test:** `command-string-runs-every-line`.

### 5. Scripts read their own text as standard input

- **Seen:** `(read-line)` in a script returned the next script line,
  which was then never executed.
- **Fix:** scripts and `-c` strings are read from their own stream.
  `*standard-input*` stays the process's input.
- **Test:** `script-stdin-is-process-input`.

### 6. Children inherited SIGPIPE ignored

- **Seen:** `(pipe (yes) (head "-1"))` printed "yes: standard output:
  Broken pipe". The children's signal status showed SIGPIPE ignored.
- **Fix:** the SBCL `posix_spawn` call resets SIGPIPE to default, as it
  already did for SIGTTIN, SIGTTOU and SIGTSTP. The CCL backend already
  did this.
- **Tests:** `children-get-default-sigpipe`; `tests/child-signals.c` now
  also checks SIGPIPE.

### 7. Executables without `#!` failed

- **Seen:** an executable file holding only `echo hi` failed with
  "Cannot spawn ...: errno 8" and status 1.
- **Fix:** on ENOEXEC the program is run with /bin/sh, as POSIX shells
  do. This is done in both the SBCL and CCL backends. Launch errors now
  show the system's message (`strerror`) and return 126.
- **Test:** `executable-without-shebang-and-permissions`.

### 8. A non-executable file was "command not found"

- **Seen:** `./notes.sh` without execute permission reported "command
  not found" with status 127.
- **Fix:** an existing file that is not a directory now reports
  "permission denied" with status 126. A missing file is still 127.
- **Test:** `executable-without-shebang-and-permissions`.

### 9. Unreadable messages for incomplete Lisp and Ctrl-C

- **Seen:** incomplete Lisp at the end of a script printed "end of file
  on #<dynamic-extent STRING-INPUT-STREAM (unavailable) ...>". Ctrl-C
  during a long evaluation printed "Interactive interrupt at
  #x7F92F13274ED" with status 1.
- **Fix:** the first case now prints "incomplete Lisp form". Ctrl-C now
  prints "interrupted" and returns status 130.
- **Tests:** `incomplete-lisp-at-end-of-input`; PTY: Ctrl-C during
  `wait`.

## Missing commands that were added

```lisp
((command        what-it-does                                      test-group)
 ("kill"         "signal %job, pid or -pgid; -SIG, -s SIG, -l"      "kill-builtin")
 ("wait"         "wait for all jobs, a %job or a pid; job status"   "wait-builtin")
 ("pushd"        "save the directory and change; no arg swaps"     "directory-stack")
 ("popd"         "return to the last saved directory"               "directory-stack")
 ("dirs"         "show the stack; -v numbered, -c clears"           "directory-stack")
 ("type"         "builtin, program in PATH, Lisp function/macro"    "type-builtin")
 ("source"       "run a script in the current shell; also ."        "source-builtin")
 ("history"      "list the history; history N lists the last N"     "history-builtin")
 ("umask"        "show or set the file creation mask"               "umask-builtin")
 ("$? and $$"    "last exit status and the shell's process id"      "status-and-pid-variables"))
```

Notes on the new commands:

- Before this change, the external `kill` could not use job specs: `kill
  %1` failed with "failed to parse argument: '%1'". The builtin `kill`
  sends SIGCONT after TERM, HUP or INT to a stopped job, so the job can
  act on the signal. It also aborts the job's `(:lisp ...)` stages. A
  process group target needs `kill -- -PGID` or `kill -TERM -PGID`. A
  lone `-9` is always taken as a signal.
- The first version sent that SIGCONT directly. The PTY test then failed
  now and then: `wait %1` right after `kill %1` still saw the stale stop
  and returned 148 instead of 143, every time when both ran on one line.
  `kill` now resumes through the same path as `bg`, which acknowledges
  the resume. The PTY test runs kill and wait on one Lisp line, so a job
  report printed between two prompts cannot retire the job first (then
  `wait %1` rightly answers "no such job"); 60 runs in a row passed.
- The same runs exposed a flaw in the PTY harness itself: it sometimes
  reported "EOF did not exit" although the shell had exited (a zombie).
  After the shell closed the terminal, `poll` reported the hangup at
  once, so the 100 waiting rounds passed in microseconds. The harness
  now sleeps when nothing can be read.
- `wait` removes a finished job without printing a "Done" notice. Ctrl-C
  interrupts it and leaves the job running.
- `type`, `source`, `.`, `history` and `umask` are registered command
  names backed by internal symbols (`shell-type` and so on). A normal
  `defcommand` would redefine `CL:TYPE`, which SBCL forbids. It would
  also make `source` and `history`, common local variable names in
  cclsh, special variables. `commands`, `help`, completion and
  highlighting all know the registered names. The builtin coverage gate
  lists them as `shell-type`, `shell-source`, `shell-history` and
  `shell-umask`.
- The directory stack is kept separately for each GUI terminal tab.
- `umask` is refused in GUI terminal tabs, whose programs are started by
  the terminal process, so the setting would have no effect there.

## Checked and left as they are

- **Exit hangs up jobs in every mode.** When cclsh exits, it sends
  SIGHUP to its jobs even in `-c` and script mode, so `cclsh -c 'sleep 1
  &'` never lets the job run. The CCL integration suite tests this, so
  it is deliberate. Use `wait` to let jobs finish.
- **Debugger in user threads.** A thread that user code creates itself
  (`bt:make-thread`) does not get the hooks from defect 1, so a `break`
  there still quits the process. Setting both hooks globally at startup
  would close this.
- **Wrong arity status.** `cd a b` prints "invalid number of arguments"
  with status 1. The documentation says argument errors return 2, but
  only commands with declared `:arguments` do that.
- **`export` of an unset name.** `export NAME` for an unset variable
  prints a message on standard error and returns 0.
- **Unset variables.** `$NOPE` expands to an empty argument rather than
  to no argument.
- **Piped input and external readers.** When commands come through a
  pipe (`cclsh < file`), an external program such as `cat` does not read
  the rest of the input, as it would under bash.
- **Bare `.`** is now the `source` command, so `.` alone is an argument
  error instead of a change to the current directory.

## Behaviours that were checked and are correct

- Word expansion: `~`, `$VAR`, `${VAR}`, globs, backslashes and quotes.
- Lisp substitution in command words.
- Option parsing of `defcommand` arguments.
- Job control: Ctrl-Z, `bg` and `fg` on single commands and pipelines.
- `cd` and the PWD and OLDPWD variables.
- Pipelines with redirections to and from files.
- TAB completion of a file name containing a space.

## Earlier defects found by Codex

These findings predate the second search above. Their regressions are
part of `make check`; [command-suite.md](command-suite.md) records the
first search in detail.

### Silent NUL truncation in environment variables and process arguments

- **Seen:** a name such as `A<NUL>B` accessed or changed `A`; a value or
  process argument `a<NUL>b` became `a` without an error.
- **Cause:** the foreign C string boundary treated NUL as the end of the
  string.
- **Fix:** reject NUL before reading or changing an environment binding,
  or passing arguments to a child process. Failed updates leave the
  original binding intact.
- **Tests:** `environment-invalid-names`, `environment-nul-values`,
  `environment-lookup-and-removal-nul`,
  `environment-rejected-input-is-atomic`, `nul-process-arguments`.

### Stopped jobs hung when resumed with `bg`

- **Seen:** after Ctrl-Z stopped `sleep`, `bg` did not return a prompt.
- **Cause:** continued events were not requested or decoded correctly
  for both platforms; waiting for a continued notification alone could
  also leave the recorded state stopped.
- **Fix:** request and decode continued events using the platform's
  constants. A successful SIGCONT acknowledges continuation through a
  generation guard, preserving a newer stop or exit event. Foreground
  startup no longer sends an unnecessary SIGCONT.
- **Tests:** the real PTY stop/resume sequence and
  `job-continuation-generation-guard`.

### Commands executed despite unfinished quotes

- **Seen:** `cclsh -c "printf 'unterminated"` printed `unterminated` and
  returned success.
- **Fix:** reject an unclosed shell quote or trailing escape before
  dispatch. Interactive input still uses the continuation prompt.
- **Tests:** `syntax-errors` and `incomplete-shell-forms`.

## Earlier problems reported by the user

### Output appeared at the top of a blank page

- **Seen:** command output was followed by enough blank space that the
  user had to scroll up to find the answer.
- **Fix:** remove excessive prompt padding and keep the next prompt
  below the command output, using the terminal's actual dimensions.
- **Tests:** exact command/result ordering in the graphical test and
  bounded padding in `tests/standalone-pty.c`.

### There was no independent terminal emulator

- **Seen:** CCLSH needed another terminal emulator to provide its
  window.
- **Fix:** add a standalone macOS app using AppKit and a local terminal
  view, and a Linux app using GTK/VTE. Each launches the bundled shell
  through its own PTY and opens from an application icon.
- **Tests:** real graphical startup, Unicode, Ctrl-C, resizing and PTY
  geometry; installed app and portable package checks.

### There were no tabs

- **Seen:** the independent terminal initially provided only windows.
- **Fix:** add native Mac tabs and Linux notebook tabs, each with a
  separate shell and scrollback. Add keyboard shortcuts and the Lisp
  commands `(tab)`, `(xtab)`, `(ntab)` and `(ptab)`.
- **Tests:** create and switch tabs, check distinct processes and
  output, close a tab, then verify its neighbour still runs commands.

## Additional findings during the sbcl-sh-1.2 review

### `kill -CONT` could leave the job recorded as stopped

- **Cause:** the new command sent SIGCONT directly, bypassing the
  continuation acknowledgement already used by `bg` and `fg`.
- **Fix:** use the same guarded continuation path for `kill -CONT`.
- **Test:** stop a foreground job in the real PTY, resume it with `kill
  -CONT`, verify `jobs` reports Running, then foreground and stop it
  again before testing termination and `wait`.

### `kill -l` accepted junk after a numeric status

- **Seen:** `kill -l 143junk` was accepted as status 143.
- **Fix:** require the entire numeric argument to parse successfully.
- **Test:** `kill-builtin` now rejects `143junk` with status 1.

## Verification during the sbcl-sh-1.2 review

The local Mac run passes the complete `make check`, including 57 command
suite groups and 493 assertions. The earlier 56-group result above is
from Linux; the Mac suite includes the additional app-discovery group.

The new PTY test uses a small child program that acknowledges SIGCONT.
It waits for that acknowledgement before sending another Ctrl-Z, rather
than guessing that a foreground handoff means resuming has finished.

### Rebuilt Mac apps could lose a usable bundled runtime

- **Seen:** the command-line runtime worked, but its byte-identical copy
  inside a repeatedly rebuilt app exited with SIGKILL (status 137).
- **Fix:** construct a fresh generated app bundle instead of overwriting
  previously executed binary files in place.
- **Test fix:** the graphical self-test now fails if the shell or PTY
  exits, or its test window closes, before all assertions finish. An
  early shell failure can no longer produce a successful check.

## Earlier `edit` discovery bug

- **Seen:** on the user's Mac, `edit` launched Neovim even though
  Chezweb and Emacs were present.
- **Cause:** Chezweb was added to PATH in `.zshrc`, and Emacs was a zsh
  alias pointing into Emacs.app. An app launched from its icon did not
  inherit those interactive zsh settings. The original lookup searched
  only PATH.
- **Fix:** search PATH, the current account's runtime `~/.local/bin`,
  standard system command folders, and Mac user/system app folders. Keep
  Chezweb, terminal Emacs and Neovim in that priority order. A
  source-built Chezweb can be installed or linked in its owner's
  `~/.local/bin`; the distributed shell has no developer-specific path.
- **Tests:** `editor-discovery-path-precedence`,
  `mac-editor-app-discovery`, `editor-discovery-follows-runtime-home`
  and `edit-selection-and-filenames`. The runtime-home test switches
  between two accounts' home directories, including a path with spaces,
  in the same process. This fix shipped in sbcl-sh-1.1.

## Duplicate CCLSH launcher icons

- **Seen:** the Mac launcher showed the installed app and a generated
  build app. Removing the command-line executable did not help.
- **Cause:** Spotlight indexed `build/CCLSH.app`; launching graphical
  tests registered it with Launch Services again after manual removal.
- **Fix:** build the generated app inside `build/apps.noindex` and
  unregister that test app when the graphical check finishes. Building
  automatically retires the old generated `build/CCLSH.app` location.
  The paths are relative to each checkout and apply to every user; no
  username or personal configuration is used. Keep the installed
  application in the normal Applications folder.
- **Checks:** run `make check`, then confirm the launcher registry and
  Spotlight list only the installed app.

## Shared PATH follow-up in sbcl-sh-1.21

- **Seen:** the standalone Mac app added its own PATH entries, while zsh
  and the Finder login session could have different environments.
- **Fix:** preserve the inherited PATH exactly. The README explains
  configuring the normal shell PATH and publishing it to the GUI login
  session with `launchctl setenv`. An optional generic login agent
  repeats that operation using the account's zsh startup files.
- **Test:** `tests/pty-path.c` starts a real PTY child and checks exact
  inheritance for a PATH containing spaces, an empty PATH and an unset
  PATH. Editor lookup itself does not mutate PATH.

## Duplicate apps after changing installation scope

- **Seen:** a previous per-user installation and a new system-wide
  installation both appeared in the launcher. Only the new system
  copy contained the backdoor changes. The build-copy cleanup did not
  address this pair.
- **Cause:** installation always copied into its default destination,
  without first checking for an existing app in the other standard
  installation folder.
- **Fix:** choose an existing installation before copying: prefer the
  system app, then the invoking account's per-user app. A fresh install
  uses the system folder. Under sudo, resolve the original account's
  home instead of assuming root's home. Staging with DESTDIR keeps its
  explicit packaging destination.
- **Test:** `tests/macos-app-location.sh` repeats installs with a fresh
  system location and with a pre-existing per-user app, asserting one
  app after every cycle. It also checks system preference when both
  copies predate the fix.

An explicit APPSDIR selecting another installation folder is now
refused while an installed app exists. This check runs before copying,
so it prevents creation of a second app rather than cleaning one up
afterward. DESTDIR packaging is excluded from that installed-app rule.

The installer also handles duplicates created before this fix. After a
successful system-app copy, it moves the older per-user app into
`~/Applications/CCLSH-backups.noindex`, preserving its contents while
removing it from launcher discovery. A regression checks preservation
and repeated installation. Staged package installs skip this step.

Version safety: location does not establish age. Compare numeric release
versions before retiring a duplicate, in either folder. Equal or unknown
versions are preserved; file timestamps are not used as proof of age.
Tests cover a newer user copy, equal and missing versions, and numeric
comparison of 1.100 against 1.22.

Preserving two versions now prints an explicit WARNING, both app paths
and the removal command. `make uninstall-app APPSDIR=...` unregisters
and removes the selected app without touching the other installation.
`make uninstall` also removes command-line files; `make clean` removes
build files. Regression tests check the warning and staged app removal.

## Finder PATH and a home startup file

- **Seen:** Chezweb was present in zsh's PATH but absent from a CCLSH
  app opened from Finder. Finder does not run zsh startup files.
- **Fix:** support `~/.cclshrc`, preferring it over the legacy XDG
  startup file. `(inherit-path-from-shell "/bin/zsh")` imports zsh's
  login and interactive PATH; other variables remain unchanged.
- **Tests:** `home-rc-precedence-and-safe-mode` covers fallback,
  precedence, safe/plain command startup and recovery from rc errors.
  `inherit-path-probe-and-editor-discovery` checks noisy startup,
  spaces and Unicode in paths, Chezweb execution, configured startup,
  and unchanged PATH after failed or incomplete probes.

`make` now creates `.cclshrc` when missing, records the selected shell's
PATH import, and carries over the old startup file's settings. Existing
files are preserved. Root and staged builds skip this account setup.
`configure-creates-home-rc-without-overwriting` checks creation, private
permissions, imported settings and preservation on repeated setup.
`bash-interactive-path-probe` checks `.bashrc` mode (`:login nil`).

The PATH import also forwards the current tab's environment to its child
shell. `path-import-preserves-tab-environment` checks that it does not
substitute the server's environment or change another tab's PATH.

## Window closes after PATH import

- **Seen:** typing into a newly configured CCLSH window closed it.
- **Cause:** the interactive zsh used to read PATH could take the
  controlling terminal's foreground process group. CCLSH then received
  input/output errors on input and exited after repeated failures.
  Safe-mode GUI tests skipped the configuration that triggered it.
- **Fix:** preserve and restore terminal ownership and attributes around
  the PATH probe, including its error path.
- **Tests:** run the real PTY suite with startup configuration enabled,
  asserting terminal ownership before typing. Also run the Mac GUI
  self-test in a disposable home with PATH import enabled.

## PATH import from bash hung before the first prompt

- **Seen:** with `(inherit-path-from-shell "/bin/bash")` in `.cclshrc`,
  cclsh showed no prompt at all. The configured PTY test, run with bash
  instead of zsh, timed out on its first `$`.
- **Cause:** the PATH probe ran the interactive shell with a private
  process group, in the background of the terminal. An interactive bash
  tries to take the terminal, receives SIGTTOU, and stops; cclsh waited
  for it forever. zsh happened to proceed, then kept the terminal, which
  is the previous entry's bug.
- **Fix:** run the probe as an ordinary foreground job, through
  `pipeline-capture`, the job control that runs a typed command. The
  shell may claim the terminal while it reads its startup files; the job
  machinery gives the terminal back when it ends, and the previous fix
  still restores ownership and attributes. Standard error is captured
  with the output, and the probe's status no longer becomes the status
  of the line that called it.
- **Tests:** the configured PTY test now writes `.zshrc` and `.profile`
  fixtures that add a folder to PATH, checks that the folder reached
  cclsh, and runs with zsh and with bash (`make check` runs both).

## The Windows build stopped at SIGCONT

- **Seen:** the Windows installer workflow failed while compiling
  `source/sbcl/terminal.lisp`; no installer was made.
- **Cause:** the SBCL build loaded the Unix terminal and process
  backends on every system. They name SIGCONT, termios, `posix_spawn`
  and `waitpid`, which the native Windows SBCL does not have. Command
  lookup also assumed `:` between PATH folders, `/` at the start of an
  absolute name and an executable permission bit.
- **Fix:** `cclsh.asd` loads `sbcl/win32-terminal.lisp` and
  `sbcl/win32-process.lisp` on Windows, and leaves out the session
  server. They use the console API, Windows handles, `CreateProcess`
  through `run-program` and `TerminateProcess`. Command lookup uses `;`,
  drive names and PATHEXT on Windows. The line editor reads a console
  through Clinedi's Windows stream, because SBCL's own console reader
  drops the Enter key in raw mode.
- **Tests:** `windows-backends-match-unix` checks that each Windows
  backend defines every public name of its Unix twin. The workflow
  builds and runs `cclsh.exe` on Windows.


## Windows console redraw and missing directory commands

Wine displayed successive edits on separate rows. The Windows backend
ignored failures to enable raw console modes. It now checks both mode
changes and restores the saved settings if either fails. Wine defaults
to ordinary console line input, without ANSI redraw or prompt markers.
`CCLSH_CONSOLE=basic` requests this mode; `CCLSH_CONSOLE=vt` requests the
full line editor. Basic mode uses the console's own editing and echo.

Windows also lacked `ls` and `dir`: neither is a standalone program in
an ordinary Windows installation. Both are now CCLSH commands that list
files and folders, including paths containing spaces. These commands
accept file and directory names; Unix ls flags and cmd dir switches
are not implemented.

`tests/windows-console.c` types a Lisp expression into an actual Windows
console, checks that each key stays on the same row, and verifies the
result. The workflow runs this regression in both full and basic modes.
`portable-directory-listing-with-spaces` checks directory listing.

## Windows directory commands missing at the interactive prompt

The Windows `ls` and `dir` definitions were internal to the CCLSH
package, so CCLSH-USER could not see them. CI had external utilities on
PATH and accepted their output instead. Both symbols are now exported.
`pwd` is a builtin too. The workflow clears PATH and checks the exact
listing of a fixture directory, builtin resolution in CCLSH-USER, and
all three commands from the installed executable outside the repository.

The Windows console package did not handle `(tab)`. It now launches the
same executable in a Windows Terminal tab, preserving the directory.
`(xtab)` exits the shell in the current tab. `(ntab)` and `(ptab)` select
the next and previous Windows Terminal tabs through `wt.exe`.
The launch-argument regression covers paths with spaces. Windows builds
also embed their source commit in `--version` to identify revised builds.

## Wine basic console lost prompt colours

Basic input mode disabled all ANSI presentation, which also removed
prompt colours. It now preserves colour output while keeping cursor
redraw and OSC prompt markers disabled. The Windows console regression
checks the actual screen colour of the package name in both full and
basic input modes, along with stable typing and Lisp evaluation.

## Windows TAB completion inserted absolute paths twice

Directory enumeration removed only forward slashes from native entry
names. Windows returned backslashes, so the whole absolute path became
the supposed basename and completion appended it to the existing prefix.
Basename extraction now recognizes both separators on Windows, and
completed Windows paths use forward slashes. Unix filenames retain
literal backslashes. Tests cover drive and UNC basenames, relative and
absolute completion, hidden folders, nested paths and spaces. Windows
runs the complete-line candidates through the actual command parser.

## Mac tab commands depended on keyboard focus

The graphical regression exposed another tab race: a shell's tab request
looked up the app's key window, which can be absent while another app
has focus. New tabs now attach to the requesting shell's window, and
next/previous selection uses that window's tab group directly. The
existing graphical Lisp-tab regression exercises creation, both directions
and closing a tab with a surviving sibling.

## Completion searched the startup directory after cd

File enumeration merged relative patterns with the Lisp reader's default
pathname, which still named the startup folder after cd. It now resolves
patterns against the shell's actual current directory. The named
`completion-after-cd-uses-current-directory` regression enters a folder
with spaces and checks completion of a file that exists only there.

## Windows package omitted standard file utilities

The ZIP shipped the shell but not basic Unix programs such as rm, cp and
mv. Linux and macOS supplied those through PATH; a plain Windows system
did not. Windows now includes Microsoft's native coreutils package,
pinned to release 2026.9.3 and its published SHA-256. Licenses and notices
are distributed with the bundle. No PATH mutation is needed.

Small native launchers forward each utility's arguments directly to the
multicall binary, without a command interpreter. Unicode and Windows
quoting are preserved. Job objects keep terminated launchers from leaving
utility children behind. Windows tests exercise temporary fixture files
with spaces, wildcard removal, recursive removal, nonzero error statuses
and a cat/head pipeline with PATH cleared. The fallback lookup regression
also checks that the inherited PATH is preserved and takes precedence.

## Lisp relative file access after cd

The SBCL directory setter changed the OS directory but left Lisp's
default pathname pointing at the startup directory. Relative Lisp file
access could consequently write in the wrong folder. The setter now
updates both, as it already did for session-local directory changes.
`lisp-relative-files-follow-cd` creates a file in a temporary directory
with spaces and verifies its actual location.

## Windows supplementary Unicode process arguments

SBCL's Windows process interface encodes foreign strings as UCS-2.
An emoji in a filename therefore failed before the child could start.
The process backend now supplies supplementary argument characters as
UTF-16 surrogate pairs. Tests check the encoding boundaries and create
and remove an emoji-named file through the bundled Windows utilities.

## History lost after a damaged line

Seeded random walks (`tests/random-walk.lisp`, added to `make check`)
write history files as `history-append` does, with damaged lines between
the entries. Loading read the file with `read`: one line that did not
read, such as `)`, `#.(...)`, an unclosed `(` or a byte that is not
UTF-8, ended the loading, so every later entry was lost at every start.
`#+` was worse: it silently swallowed the entry after it.

The loader now reads entries as `prin1` writes them, a string at the
start of a line, skips any other line and decodes invalid bytes as
U+FFFD. Nothing in the file is evaluated or interned. The regression
`history-load-skips-damage` loads a file with each kind of damage.

The walks also feed random keys (arrows, Alt and CSI-u keys, pastes,
combining accents, ZWJ emoji, flags) to Clinedi's editor and to the
whole interactive line loop with random terminal sizes, and check that
completed words escaped by `completion--escape` come back unchanged from
`command-line-words`. 1500 walks of 400 keys found nothing else.

## Wait returned an old stop after kill

A delayed child-status notification could arrive between `kill %1`
and `wait %1`. On macOS, this sometimes made `wait` return the old stop
status while termination was still pending. This blocked the 1.38
release even though the Windows and Linux packages passed.

Jobs now remember a successful termination request. If `wait` then
receives a stop notification, it resumes the group and keeps waiting
for its final status. Ordinary stopped jobs still return their stop
status. The `kill-wait-delayed-stop` regression reproduces the event
ordering without relying on machine speed.
