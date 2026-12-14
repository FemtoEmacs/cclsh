# cclsh — SBCL fork

A compiled Common Lisp shell, based on
[lambda-symbolics/cclsh](https://github.com/lambda-symbolics/cclsh).
This fork uses **SBCL**, with native Linux AMD64/ARM64 installers and
macOS Apple Silicon/Intel source builds. The current version is
**2.1.0-sbcl.2**.

## Open CCLSH as an application

CCLSH now has **its own terminal window and launch icon**.

- **macOS:** open `CCLSH.app` in `~/Applications`, or search for **CCLSH**
  in Spotlight. You can keep its icon in the Dock.
- **Linux:** after installing the package, select **CCLSH** from your
  applications menu. The desktop launcher opens its own window.

The window starts a separate CCLSH session. Commands, Lisp results and the
next prompt appear together in that window. It supports scrollback,
selection, clipboard copy/paste, Unicode, resizing and adjustable text size.

| Action | macOS | Linux |
| --- | --- | --- |
| New window | Command-N | Ctrl-Shift-N |
| Copy selection | Command-C | Ctrl-Shift-C |
| Paste | Command-V | Ctrl-Shift-V |
| Larger/smaller text | View menu, Command-=/Command-- | Terminal menu, Ctrl-+/Ctrl-- |
| Close window | Command-W | Ctrl-Shift-W |
| Interrupt a command | Ctrl-C | Ctrl-C |

`cclsh` remains available for command-line scripts. The independent Linux
window's executable is `cclsh-terminal`; the application menu launches it
for you.

### Download the macOS application

Download the build for your Mac, unzip it, and move **CCLSH.app** into your
Applications folder:

- [CCLSH 2.1.0-sbcl.2 — macOS Apple Silicon](https://github.com/FemtoEmacs/cclsh/releases/download/v2.1.0-sbcl.2/cclsh-2.1.0-sbcl.2-macos-arm64.zip)
- [CCLSH 2.1.0-sbcl.2 — macOS Intel](https://github.com/FemtoEmacs/cclsh/releases/download/v2.1.0-sbcl.2/cclsh-2.1.0-sbcl.2-macos-amd64.zip)

The prebuilt Apple Silicon app requires macOS 26 or newer; the Intel app
requires macOS 15 or newer. Source builds use the OS requirements of your
installed SBCL and compiler.

The app includes the shell, SBCL and its libraries. These builds are ad-hoc
signed rather than Apple-notarized; a downloaded copy may need approval
in macOS System Settings → Privacy & Security. Building locally with the
commands below also creates the application.

## Using CCLSH-USER

Open the **CCLSH** application. Its prompt looks like this:

```text
(CCLSH-USER) ~/cclsh $
```

`CCLSH-USER` is your Lisp workspace, called a **package**. It is not a
username.

The next part shows your current folder, and `$` means the shell is
ready for input. Type a command after it and press Enter; do not type
the prompt itself.

Ordinary commands work directly:

```text
pwd
ls
cd /tmp
```

A line beginning with `(` runs Lisp instead:

```lisp
(* 3 4 5 6)
```

The answer, `360`, appears below the command. You can also define
functions:

```lisp
(defun square (x) (* x x))
(square 12)
```

Definitions remain available in the current session. Put definitions
you want to keep in the configuration file described below. Type
`help` for the built-in manual, `exit` to leave, or press Ctrl-D on an
empty input line. Ctrl-C interrupts a running command.

### Configuration file and prompt

Edit or create `~/.config/cclsh/startup.lisp` with your usual text
editor. If `XDG_CONFIG_HOME` is set, the file is instead
`$XDG_CONFIG_HOME/cclsh/startup.lisp`. The file contains Lisp forms
and is loaded when an interactive shell starts. It does not require
recompiling the shell.

For a short prompt showing just the current package, put this in the
file:

```lisp
(in-package #:cclsh-user)

(setf cclsh:*prompt-function*
      (lambda (&key &allow-other-keys)
        (format nil "(~a) > " (package-name *package*))))
```

The prompt becomes `(CCLSH-USER) > `. To restore the standard package,
folder and `$` prompt, replace that setting with:

```lisp
(setf cclsh:*prompt-function* nil)
```

Restart cclsh to apply your changes. Alternatively, reload the file
from the running shell:

```lisp
(load "~/.config/cclsh/startup.lisp")
```

Use the actual configuration path here if you changed
`XDG_CONFIG_HOME`. `CCLSH_SAFE=1 cclsh` starts without loading this
file, useful if a configuration mistake prevents normal startup.

### Cursor appearance

The **prompt** is the text before your input; the **cursor** is the
block or bar marking where you type. CCLSH starts with a block cursor.
Configure its shape and blinking in your startup file, as shown below.

You can also request a cursor shape from `startup.lisp`. For a steady
block, add:

```lisp
(format t "~c[2 q" #\Esc)
(finish-output)
```

The space before `q` is required. Change `2` to choose another shape:

| Number | Cursor |
| --- | --- |
| 1 | Blinking block |
| 2 | Steady block |
| 3 | Blinking underline |
| 4 | Steady underline |
| 5 | Blinking vertical bar |
| 6 | Steady vertical bar |
| 0 | Terminal default |

These requests work in terminals supporting the cursor-style escape
sequence. Cursor color follows the application's theme.
Another program can change the cursor shape afterward; reload the
configuration to request it again.

## Linux installers — version 2.1.0-sbcl.2

No Lisp installation or compiler is needed. Choose the package for your CPU:

| CPU | Debian/Ubuntu installer | Portable installer |
| --- | --- | --- |
| AMD64 (Intel/AMD, `x86_64`) | [cclsh 2.1.0-sbcl.2 — AMD64 .deb](https://github.com/FemtoEmacs/cclsh/releases/download/v2.1.0-sbcl.2/cclsh-2.1.0-sbcl.2-linux-amd64.deb) | [cclsh 2.1.0-sbcl.2 — AMD64 .tar.gz](https://github.com/FemtoEmacs/cclsh/releases/download/v2.1.0-sbcl.2/cclsh-2.1.0-sbcl.2-linux-amd64.tar.gz) |
| ARM64 (`aarch64`) | [cclsh 2.1.0-sbcl.2 — ARM64 .deb](https://github.com/FemtoEmacs/cclsh/releases/download/v2.1.0-sbcl.2/cclsh-2.1.0-sbcl.2-linux-arm64.deb) | [cclsh 2.1.0-sbcl.2 — ARM64 .tar.gz](https://github.com/FemtoEmacs/cclsh/releases/download/v2.1.0-sbcl.2/cclsh-2.1.0-sbcl.2-linux-arm64.tar.gz) |

These packages are built on Ubuntu 24.04. Use `uname -m` to check your CPU.
The `.deb` records its required system-library versions; older distributions
may need a source build. The portable bundle also needs compatible glibc;
it is not an Alpine/musl build.

On Ubuntu 24.04 or a compatible Debian-based system, open a terminal in your
download folder and install the matching package. For AMD64:

```sh
sudo apt install ./cclsh-2.1.0-sbcl.2-linux-amd64.deb
```

Then open **CCLSH** from your applications menu.

For ARM64, substitute `arm64` for `amd64`. Remove a Debian installation with
`sudo apt remove cclsh`.

To install without administrator access, extract the matching `.tar.gz`,
enter its folder, and run:

```sh
sh install.sh
```

Then open **CCLSH** from your applications menu. The portable window requires
GTK 3 and VTE 2.91 system libraries; the `.deb` installs these automatically.

All installer downloads and SHA-256 checksums are also available on the
[version 2.1.0-sbcl.2 release page](https://github.com/FemtoEmacs/cclsh/releases/tag/v2.1.0-sbcl.2).

## Build on macOS

Install Apple's command-line tools (`xcode-select --install`, including Swift),
SBCL and make.

If you use Homebrew, `brew install sbcl` supplies SBCL. Apple's
command-line tools already include make and a C compiler.

From this directory:

```sh
make
make check
make install
```

`make` builds CCLSH.app as well as the bundled Lisp sources and the native
syntax-highlighting library. It needs no Clozure CL, Quicklisp, Nix,
or network connection. ASDF is included with SBCL and is used
internally; there is nothing else to install.

The first build takes longer because it compiles the bundled language
grammars.

`make install` installs `~/Applications/CCLSH.app` and these command-line\nfiles for your account:

- `~/.local/bin/cclsh`
- `~/.local/lib/cclsh/libcolorlisp-tree-sitter.so`
- `~/.local/share/cclsh/licenses/`

Run it directly:

```sh
~/.local/bin/cclsh --version
~/.local/bin/cclsh
```

To use `cclsh` without its full path, add `~/.local/bin` to your
existing shell's PATH. For the current session: `export
PATH="$HOME/.local/bin:$PATH"`.

The installed application includes the SBCL runtime and all Lisp
libraries.

It needs neither an installed SBCL nor the source checkout to run.
Keep its bundled native library at the installed location. No Lisp
knowledge is needed to start it or run external commands.

Build on each architecture with its matching SBCL and C compiler. An
Apple Silicon build produces an ARM64 executable; an Intel build
produces an x86-64 executable. These are native builds, not a
universal binary. The GitHub workflow builds, tests and installs
independently on both architectures.

To install elsewhere, use `make install PREFIX=/your/directory`. For
packaging, use `make install PREFIX=/usr/local
DESTDIR=/staging/directory`.

The executable finds its library beside itself (the build layout), or
in `../lib/cclsh` relative to its actual executable (the installed
layout). `make uninstall` removes the files installed under the
selected prefix. `make clean` removes generated build files. `SBCL`,
`SBCL_FLAGS` and `CC` may be set when building.

## Try it

From your existing shell:

```sh
cclsh -c 'echo hello'
cclsh -c '(+ 20 22)'
cclsh -c '(pipe (echo "abc") (rev))'
cclsh help
```

Inside cclsh, ordinary command names run external programs or
builtins. A line beginning with `(` evaluates Common Lisp. Existing
upstream cclsh syntax is preserved: pipelines currently use `(pipe
...)`, not the POSIX `|` operator.

User configuration lives in `~/.config/cclsh/startup.lisp`.
`CCLSH_SAFE=1 cclsh` skips personal startup/history files.

## Build on Linux

On Ubuntu 24.04, install the build and graphical-test dependencies:

```sh
sudo apt install sbcl build-essential pkg-config libgtk-3-dev libvte-2.91-dev xvfb xauth
make
make check
make install
```

The default installation is for your account. `make install PREFIX=/usr/local`
installs system-wide when run with the necessary permissions. `make install-app`
installs only the independent application after building it. For command-line
use on a server, `make build/cclsh` builds only the Lisp shell.

## What make check verifies

The tests run the **compiled executable**, not a source launcher. They
cover external commands, Lisp evaluation/substitution, pipelines with
external and Lisp stages, script arguments, Unicode,
globbing/symlinks, child signal settings, status/error propagation,
runtime environment and working directory, piped input and syntax
highlighting. A clean-home test restricts PATH to system commands, so
neither SBCL nor Quicklisp can be used by the executable. A C test
opens a real terminal and checks interactive evaluation, Ctrl-C while
a child runs, terminal resizing and Ctrl-D exit. It also checks exact
terminal dimensions and rejects excessive prompt padding that would
scroll answers away. Every wait has a timeout.

Graphical checks also start the independent application, verify rendered
command/result order and Unicode, interrupt a child command, and compare the
renderer's rows/columns with the actual PTY after resizing. macOS opens a brief
test window; Linux uses Xvfb. `make check-app` runs only these graphical checks.

The command-line tests can also be run on an installed copy:

```sh
sh tests/standalone.sh "$HOME/.local/bin/cclsh"
CCLSH_SAFE=1 build/standalone-pty "$HOME/.local/bin/cclsh"
```

This is the fork's focused SBCL suite. The upstream CCL-specific suite
remains in `tests/check.lisp`; it has not been relabeled as an SBCL
test.

## Plan

1. Standalone SBCL shell with macOS and Linux source builds.
2. Independent desktop terminal application and Linux AMD64/ARM64 installers
   (this release).
3. Native Windows backend and installer.
4. POSIX shell syntax/behavior and Chezweb integration.

The current shell retains upstream cclsh syntax. POSIX compatibility is a
later stage. Native Windows needs replacements for Unix process groups,
signals, terminal controls and descriptor handling.

## Terminal implementation

The macOS app owns an AppKit window and a PTY connected directly to the
bundled shell. System WebKit and vendored xterm.js render the terminal
inside that window. The Linux application uses a GTK window and VTE's
terminal widget. Neither frontend starts another terminal-emulator
application. Every asset needed by the Mac renderer is packaged locally.

## Sources and licenses

Upstream source at commit `4dbe99164264bf2d53903205e43c2f43e8d50b0f`.
Original cclsh code uses the ISC license in `LICENSE`. Bundled
libraries retain their own licenses and notices; see `VENDORED.md` and
each vendor directory.

The old CCL Makefile is preserved as `Makefile.ccl`, and upstream
documentation remains in `docs/` and `README.org` for reference. Its
CCL/Nix/Quicklisp build instructions do not apply to this SBCL fork.

### Terminal tabs

Each tab has its own shell, current directory and scrollback. Closing a tab
leaves the other sessions running. A running foreground command prompts for
confirmation before its tab is closed.

| Action | macOS | Linux |
| --- | --- | --- |
| New tab | Cmd-T | Ctrl-Shift-T |
| Close tab | Cmd-W | Ctrl-Shift-W |
| Next tab | Cmd-Shift-] | Ctrl-PageDown |
| Previous tab | Cmd-Shift-[ | Ctrl-PageUp |
| New window | Cmd-N | Ctrl-Shift-N |

The File menu on macOS and Terminal menu on Linux also offer these commands.
On Linux, drag tabs to reorder them or use the × button to close a tab.

You can also control tabs with Lisp forms at the CCLSH prompt:

| Lisp command | Action |
| --- | --- |
| `(tab)` | Open a new tab |
| `(xtab)` | Close the current tab |
| `(ntab)` | Switch to the next tab |
| `(ptab)` | Switch to the previous tab |

These commands work in the CCLSH application on macOS and Linux.

Inside a Lisp expression, TAB completes only function names accessible in the
current package (including inherited functions). For example, `(nta` followed
by TAB becomes `(ntab`; type `)` to finish the call. Completion inserts no
extra space or parentheses. Variables, keywords, macros and special operators
are excluded. Strings and comments are left alone. Shell commands and paths
keep their usual completion outside Lisp expressions.

### Command regression suite

Run `make check` after every modification. It checks the compiled shell's
builtin commands, pipelines, redirections, scripts, Unicode and malformed
inputs, along with real terminal job control and graphical tabs/completion.
A coverage gate requires a test group for every registered builtin.

[Test instructions and coverage](tests/COMMAND-TESTS.md) explain each layer.
The [bug-search report](tests/reports/command-suite.md) records confirmed bugs,
local fixes and the remaining SBCL limitation of `edit`.
