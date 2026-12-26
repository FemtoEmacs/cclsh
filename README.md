# cclsh — SBCL fork

A compiled Common Lisp shell, based on
[lambda-symbolics/cclsh](https://github.com/lambda-symbolics/cclsh).
This fork uses **SBCL**, with Windows x86-64 and Linux AMD64/ARM64
installers, plus macOS Apple Silicon/Intel applications and source builds. The current version is
**sbcl-sh-1.39.2**.

## Open CCLSH as an application

CCLSH now has **its own terminal window and launch icon**.

- **macOS:** open `CCLSH.app` in Applications, or search for **CCLSH**
  in Spotlight. You can keep its icon in the Dock.
- **Linux:** after installing the package, select **CCLSH** from your
  applications menu. The desktop launcher opens its own window.

The window starts a separate CCLSH session. Commands, Lisp results and
the next prompt appear together in that window. It supports scrollback,
selection, clipboard copy/paste, Unicode, resizing and adjustable text
size.

```lisp
((action macos linux)
 ("New window" "Command-N" "Ctrl-Shift-N")
 ("Copy selection" "Command-C" "Ctrl-Shift-C")
 ("Paste" "Command-V" "Ctrl-Shift-V")
 ("Larger/smaller text" "View menu, Command-=/Command--" "Terminal menu, Ctrl-+/Ctrl--")
 ("Close window" "Command-W" "Ctrl-Shift-W")
 ("Interrupt a command" "Ctrl-C" "Ctrl-C"))
```

`cclsh` remains available for command-line scripts. The independent
Linux window's executable is `cclsh-terminal`; the application menu
launches it for you.

### Download the macOS application

Mac archives become available after testing on the matching Mac. If a
download is not yet attached, use the source-build instructions below.
Download the build for your Mac, unzip it, and move **CCLSH.app** into
your Applications folder:

- [CCLSH sbcl-sh-1.39.2 — macOS Apple Silicon](https://github.com/FemtoEmacs/cclsh/releases/download/sbcl-sh-1.39.2/sbcl-sh-1.39.2-macos-arm64.zip)
- [CCLSH sbcl-sh-1.39.2 — macOS Intel](https://github.com/FemtoEmacs/cclsh/releases/download/sbcl-sh-1.39.2/sbcl-sh-1.39.2-macos-amd64.zip)

The prebuilt Apple Silicon app requires macOS 26 or newer; the Intel app
requires macOS 15 or newer. Source builds use the OS requirements of
your installed SBCL and compiler.

The app includes the shell, SBCL and its libraries. These builds are
ad-hoc signed rather than Apple-notarized; a downloaded copy may need
approval in macOS System Settings → Privacy & Security. Building locally
with the commands below also creates the application.

## Install CCLSH on Windows — sbcl-sh-1.39.2

[Download CCLSH 1.39.2 for Windows](https://github.com/FemtoEmacs/cclsh/releases/download/sbcl-sh-1.39.2/sbcl-sh-1.39.2-windows-amd64-portable.zip)

Do these steps once:

1. **Download** the ZIP using the link above.
2. **Extract the ZIP:** right-click it and choose **Extract All**. Use
   **Browse** to select **Documents** itself as the destination.
3. **Unblock the launcher:** open the extracted **sbcl-sh-1.39.2** folder.
   Right-click **CCLSH.cmd**, choose **Properties**, and look at the
   bottom of the **General** tab. If **Unblock** is shown, select it,
   click **Apply**, then click **OK**.
4. **Start CCLSH:** double-click the extracted **CCLSH.cmd**.
5. **Make a desktop shortcut:** right-click that same **CCLSH.cmd** and
   choose **Show more options → Send to → Desktop (create shortcut)**.
   The shortcut appears on your desktop.

**From now on, open CCLSH with that desktop icon.** Keep the extracted
folder where it is: the icon points to it. To rename the icon to
**CCLSH**, select it and press **F2**.

No Lisp installation, administrator access, or configuration file is
needed to run the shell. Commands such as `ls`, `pwd`, `rm`, `cp`, and
`mv` are included.

The extracted folder contains:

- **bin:** CCLSH and its bundled commands.
- **Lean:** the Lean models, proofs, Lisp examples, and their instructions.
- **demanding:** the tests for a person to run and their instructions.
- **licenses:** the bundled software licenses.
- **CCLSH.cmd:** the Windows launcher.

Lean itself is installed separately; see the instructions below.

### Updating or removing an older copy

Close the old CCLSH before extracting an update. Create a new desktop
shortcut from the new version's **CCLSH.cmd**, as above. An old icon or
Start-menu entry may still open the old version; extracting a ZIP does
not update those entries.

To remove an old ZIP version, delete its extracted folder and its
shortcuts. If you installed an older version with **Setup.exe**, remove
it through **Settings → Apps → Installed apps → CCLSH → Uninstall**.
Keep your home-folder **.cclshrc**, if you have one: it holds your settings.

### Windows Terminal and Wine

In Windows Terminal, `(tab)` opens a CCLSH tab, `(ntab)` selects the next,
`(ptab)` selects the previous, and `(xtab)` exits the current shell.
Use forward slashes in shell paths, such as `C:/Users/your-name/notes`.
TAB completes relative paths and paths containing spaces.

On Linux with Wine, open a terminal in the extracted folder containing
**CCLSH.cmd** and run `wine cmd /c CCLSH.cmd`. Wine's basic input mode
retains prompt colours but does not provide interactive completion.

See [Windows details](windows/README.md) for platform differences and
antivirus information.

### Open applications and files on Windows

Run these commands at the CCLSH prompt:

```text
cmd.exe /c start winword
cmd.exe /c start tutorial.docx
```

The first starts Microsoft Word if it is installed. The second opens an
existing file in the application Windows associates with it.

To delete a directory and its contents, run this from its parent folder:

```text
cmd.exe /c rmdir /s "old-folder"
```

Replace `old-folder` with the directory name. Windows asks for
confirmation. Use `help windows` in CCLSH to see these examples again.

### Lean and .cclshrc on Windows

CCLSH inherits PATH from the process that starts it. It does not read
PowerShell's profile. If PowerShell finds Lean but CCLSH does not, check
its location before installing anything again. In **PowerShell**, run:

```powershell
(Get-Command lean.exe).Source
```

With Elan, this normally prints
`C:\Users\your-name\.elan\bin\lean.exe`. Elan manages Lean versions
and supplies the `lean` and `lake` commands.

If Lean is not installed, follow the
[official Windows instructions](https://lean-lang.org/install/manual/).
In **PowerShell**, download and run the Elan installer:

```powershell
curl.exe -L -o elan-init.ps1 https://elan.lean-lang.org/elan-init.ps1
powershell.exe -ExecutionPolicy Bypass -File .\elan-init.ps1
```

Accept the default installation. Open a new PowerShell window and run:

```powershell
elan default leanprover/lean4:stable
lean --version
```

To configure CCLSH, run this in **PowerShell**:

```powershell
notepad "$HOME\.cclshrc"
```

Allow Notepad to create the file if it is missing. Save it as
`.cclshrc`, without a `.txt` suffix, in your Windows home folder.
Keep any settings already in the file. Add the following Lisp forms
for an ordinary Elan installation:

```lisp
(in-package #:cclsh-user)

;; Add this user's Elan folder while keeping the inherited PATH.
(let ((bin (namestring
            (merge-pathnames ".elan/bin/"
                             (user-homedir-pathname)))))
  (setenv "PATH"
          (concatenate 'string bin ";"
                       (or (getenv "PATH") ""))))
```

This uses the current user's home folder; no user name is hard-coded.
If PowerShell reported another location, use its containing folder
instead. For example, for `D:\Tools\Lean\bin\lean.exe`, use this
alternative:

```lisp
(in-package #:cclsh-user)

(setenv "PATH"
        (concatenate 'string "D:/Tools/Lean/bin;"
                     (or (getenv "PATH") "")))
```

Use forward slashes inside Lisp path strings and semicolons between
Windows PATH folders. Add the folder containing `lean.exe`, not the
executable itself. Use one of the two examples above.

Restart CCLSH, then run:

```text
lean --version
lake --version
```

CCLSH loads `.cclshrc` when an interactive session starts. No rebuild,
VS Code installation, or change to the system-wide PATH is required.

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

Definitions remain available in the current session. Put definitions you
want to keep in the configuration file described below. Type `help` for
the built-in manual, `exit` to leave, or press Ctrl-D on an empty input
line. Ctrl-C interrupts a running command.

### Configuration file and prompt

`make` creates `~/.cclshrc` in your home folder if it is missing. It
selects zsh or bash and adds a PATH import. Existing `.cclshrc` files
are left unchanged; settings from the old startup file are copied into
newly created files. `sudo make install` and staged packaging do not
create a root configuration. You can also run `make configure`, or
`cclsh --configure /bin/zsh` with an installed shell.

Edit `~/.cclshrc` with your text editor. It contains Lisp forms
and loads when an interactive shell starts, or with `cclsh -lc`.
Changing it does not require recompiling CCLSH.

If `.cclshrc` is absent, CCLSH uses the previous configuration file,
`~/.config/cclsh/startup.lisp` (or
`$XDG_CONFIG_HOME/cclsh/startup.lisp`). If both exist, `.cclshrc` takes
precedence. You can explicitly load the old file from the new one when
migrating existing settings.

To reuse the PATH configured by zsh, put this in `~/.cclshrc`:

```lisp
(in-package #:cclsh-user)
(inherit-path-from-shell "/bin/zsh")
```

This starts zsh with its login and interactive settings, including
`.zprofile` and `.zshrc`, and copies its resulting PATH. It works when
CCLSH opens from Finder. For bash's `.bashrc`, use
`(inherit-path-from-shell "/bin/bash" :login nil)`. Without `:login nil`,
bash reads its login profile instead. `make` selects the interactive
form when `.bashrc` exists.
Startup messages are not mistaken for PATH. Other shell variables,
aliases and functions are not imported.

To add Chezweb directly instead, use its executable directory:

```lisp
(setenv "PATH"
        (concatenate 'string (getenv "HOME") "/mysand/chezmoi:"
                     (or (getenv "PATH") "")))
```

Use the directory where you built or installed Chezweb. The example
uses `~/mysand/chezmoi`. Restart CCLSH after editing the file, then type
`type chezweb` to check which executable it finds.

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

Restart cclsh to apply your changes. Alternatively, reload the file from
the running shell:

```lisp
(load "~/.cclshrc")
```

If you use the legacy startup file, reload that path instead.
`CCLSH_SAFE=1 cclsh` starts without loading this file, useful if a
configuration mistake prevents normal startup.

### Cursor appearance

The **prompt** is the text before your input; the **cursor** is the
block or bar marking where you type. CCLSH starts with a block cursor.
Configure its shape and blinking in your startup file, as shown below.

You can also request a cursor shape from `~/.cclshrc`. For a steady
block, add:

```lisp
(format t "~c[2 q" #\Esc)
(finish-output)
```

The space before `q` is required. Change `2` to choose another shape:

```lisp
((number cursor)
 (1 "Blinking block")
 (2 "Steady block")
 (3 "Blinking underline")
 (4 "Steady underline")
 (5 "Blinking vertical bar")
 (6 "Steady vertical bar")
 (0 "Terminal default"))
```

These requests work in terminals supporting the cursor-style escape
sequence. Cursor color follows the application's theme. Another program
can change the cursor shape afterward; reload the configuration to
request it again.

## Linux installers — version sbcl-sh-1.39.2

No Lisp installation or compiler is needed. Choose the package for your
CPU:

```lisp
((cpu debian/ubuntu-installer portable-installer)
 ("AMD64 (Intel/AMD, x86_64)" "cclsh sbcl-sh-1.39.2 — AMD64 .deb" "cclsh sbcl-sh-1.39.2 — AMD64 .tar.gz")
 ("ARM64 (aarch64)" "cclsh sbcl-sh-1.39.2 — ARM64 .deb" "cclsh sbcl-sh-1.39.2 — ARM64 .tar.gz"))
```

- [cclsh sbcl-sh-1.39.2 — AMD64 .deb](https://github.com/FemtoEmacs/cclsh/releases/download/sbcl-sh-1.39.2/sbcl-sh-1.39.2-linux-amd64.deb)
- [cclsh sbcl-sh-1.39.2 — AMD64 .tar.gz](https://github.com/FemtoEmacs/cclsh/releases/download/sbcl-sh-1.39.2/sbcl-sh-1.39.2-linux-amd64.tar.gz)
- [cclsh sbcl-sh-1.39.2 — ARM64 .deb](https://github.com/FemtoEmacs/cclsh/releases/download/sbcl-sh-1.39.2/sbcl-sh-1.39.2-linux-arm64.deb)
- [cclsh sbcl-sh-1.39.2 — ARM64 .tar.gz](https://github.com/FemtoEmacs/cclsh/releases/download/sbcl-sh-1.39.2/sbcl-sh-1.39.2-linux-arm64.tar.gz)

These packages are built on Ubuntu 24.04. Use `uname -m` to check your
CPU. The `.deb` records its required system-library versions; older
distributions may need a source build. The portable bundle also needs
compatible glibc; it is not an Alpine/musl build.

On Ubuntu 24.04 or a compatible Debian-based system, open a terminal in
your download folder and install the matching package. For AMD64:

```sh
sudo apt install ./sbcl-sh-1.39.2-linux-amd64.deb
```

Then open **CCLSH** from your applications menu.

For ARM64, substitute `arm64` for `amd64`. Remove a Debian installation
with `sudo apt remove cclsh`.

To install without administrator access, extract the matching `.tar.gz`,
enter its folder, and run:

```sh
sh install.sh
```

Then open **CCLSH** from your applications menu. The portable window
requires GTK 3 and VTE 2.91 system libraries; the `.deb` installs these
automatically.

All installer downloads and SHA-256 checksums are also available on the
[version sbcl-sh-1.39.2 release page](https://github.com/FemtoEmacs/cclsh/releases/tag/sbcl-sh-1.39.2).

## Build on macOS

Install Apple's command-line tools (`xcode-select --install`, including
Swift), SBCL and make.

If you use Homebrew, `brew install sbcl` supplies SBCL. Apple's
command-line tools already include make and a C compiler.

The same commands work on **macOS Apple Silicon and macOS Intel**:

```sh
make
make check
sudo make install
```

To build a distributable Mac ZIP, open Terminal.app in a fresh checkout
outside synchronized folders and run:

```sh
sh scripts/package-macos
```

It runs the full `make check` suite, verifies the unpacked app and writes
the ZIP and SHA-256 checksum into `dist` only after success. On Intel,
the files are `sbcl-sh-1.39.2-macos-amd64.zip` and
`sbcl-sh-1.39.2-macos-amd64.sha256`. Send both files together.

If the graphical test exits with 134 under a coding agent, repeat it in
Terminal.app on the Mac's desktop. Exit 134 remains a test failure.

To remove an existing default installation before rebuilding, run
`sudo make uninstall` first. After installing, quit any still-open CCLSH
window and reopen the application to use the new version.

The default command-line installation is `/usr/local/bin/cclsh`.
If `cclsh --version` reports an older version, run `type -a cclsh`
in Bash or Zsh to see whether a separate copy comes first on PATH.

`make` detects the operating system and native architecture. It builds
the standalone app, the SBCL shell and the syntax-highlighting library.
No separate architecture flag, Clozure CL, Quicklisp download or browser
build is needed. Use SBCL and the compiler installed for the Mac you are
building on.

`make check` runs the complete command, terminal and graphical
regression suite. Run it after every change.

`sudo make install` updates an existing CCLSH application first. It
reuses `/Applications/CCLSH.app` when present, otherwise it reuses
`~/Applications/CCLSH.app` for the account that invoked sudo. Only a
fresh installation creates the app in `/Applications`. This prevents
repeated install cycles from creating a second launcher application.

For a fresh system installation, the installed files are:

- `/Applications/CCLSH.app`
- `/usr/local/bin/cclsh`
- `/usr/local/lib/cclsh/libcolorlisp-tree-sitter.so`
- `/usr/local/share/cclsh/licenses/`

Open **CCLSH** from Applications or Spotlight. For command-line use:

```sh
/usr/local/bin/cclsh --version
/usr/local/bin/cclsh
```

The installed app includes SBCL and the Lisp libraries. It runs without
the source checkout or an installed Lisp compiler. An Apple Silicon
build is ARM64; an Intel build is x86-64. The workflow builds and tests
each separately.

Before a first installation, you can choose an installation limited
to your own account:

```sh
make install PREFIX="$HOME/.local" APPSDIR="$HOME/Applications"
```

Once installed, repeat `make install` without APPSDIR to update that
same app. An explicit APPSDIR pointing elsewhere is refused while an
existing installation is present. Uninstall first to change locations.

For packaging, both `PREFIX` and `DESTDIR` can be overridden. DESTDIR
is treated as staging, so it does not change the installed app.

The executable finds its library beside itself (the build layout), or in
`../lib/cclsh` relative to its actual executable (the installed layout).
If installation keeps two apps because their versions are equal or
unknown, it prints a warning with both paths. Remove the unwanted app
by selecting its folder:

```sh
sudo make uninstall-app APPSDIR=/Applications
# Or remove only the per-user app:
make uninstall-app APPSDIR="$HOME/Applications"
```

These commands remove only the selected app and unregister its launcher
entry. They do not remove the other app, backup copies or your settings.
Use `sudo make uninstall` to remove the default installation, including
the command-line files. Use the same PREFIX as at installation if you
changed it. `make clean` only removes build files.

`make uninstall` removes the files installed under the selected prefix.
`make clean` removes generated build files. `SBCL`, `SBCL_FLAGS` and
`CC` may be set when building.

## Try it

From your existing shell:

```sh
cclsh -c 'echo hello'
cclsh -c '(+ 20 22)'
cclsh -c '(pipe (echo "abc") (rev))'
cclsh help
```

Inside cclsh, ordinary command names run external programs or builtins.
A line beginning with `(` evaluates Common Lisp. On a shell command
line, put spaces around `|` to connect commands, as in
`ls | grep lisp`. Inside Lisp, use `(pipe (ls) (grep "lisp"))`.

User configuration lives in `~/.cclshrc`, with the old startup file as a fallback.
`CCLSH_SAFE=1 cclsh` skips personal startup/history files.

## Build on Linux

On Ubuntu 24.04, install the build and graphical-test dependencies:

```sh
sudo apt install sbcl build-essential pkg-config libgtk-3-dev libvte-2.91-dev xvfb xauth
make
make check
make install
```

The default installation is for your account. `make install
PREFIX=/usr/local` installs system-wide when run with the necessary
permissions. `make install-app` installs only the independent
application after building it. For command-line use on a server, `make
build/cclsh` builds only the Lisp shell.

## What make check verifies

The tests run the **compiled executable**, not a source launcher. They
cover external commands, Lisp evaluation/substitution, pipelines with
external and Lisp stages, script arguments, Unicode, globbing/symlinks,
child signal settings, status/error propagation, runtime environment and
working directory, piped input and syntax highlighting. A clean-home
test restricts PATH to system commands, so neither SBCL nor Quicklisp
can be used by the executable. A C test opens a real terminal and checks
interactive evaluation, Ctrl-C while a child runs, terminal resizing and
Ctrl-D exit. It also checks exact terminal dimensions and rejects
excessive prompt padding that would scroll answers away. Every wait has
a timeout.

Graphical checks also start the independent application, verify rendered
command/result order and Unicode, interrupt a child command, and compare
the renderer's rows/columns with the actual PTY after resizing. macOS
opens a brief test window; Linux uses Xvfb. `make check-app` runs only
these graphical checks.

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
2. Independent desktop terminal application and Linux AMD64/ARM64
   installers (this release).
3. Native Windows console backend and installer (available).
4. POSIX shell syntax/behavior and Chezweb integration.

The current shell retains upstream cclsh syntax. POSIX compatibility is
a later stage. Windows uses native console and process backends; see
[Windows details](windows/README.md) for job-control differences.

## Terminal implementation

The macOS app owns an AppKit window and a PTY connected directly to the
bundled shell. System WebKit and vendored xterm.js render the terminal
inside that window. The Linux application uses a GTK window and VTE's
terminal widget. Neither frontend starts another terminal-emulator
application. Every asset needed by the Mac renderer is packaged locally.

## Sources and licenses

Upstream source at commit `4dbe99164264bf2d53903205e43c2f43e8d50b0f`.
Original cclsh code uses the ISC license in `LICENSE`. Bundled libraries
retain their own licenses and notices; see `VENDORED.md` and each vendor
directory.

The old CCL Makefile is preserved as `Makefile.ccl`, and upstream
documentation remains in `docs/` and `README.org` for reference. Its
CCL/Nix/Quicklisp build instructions do not apply to this SBCL fork.

### Terminal tabs

Each tab has its own shell, current directory and scrollback. Closing a
tab leaves the other sessions running. A running foreground command
prompts for confirmation before its tab is closed.

```lisp
((action macos linux)
 ("New tab" "Cmd-T" "Ctrl-Shift-T")
 ("Close tab" "Cmd-W" "Ctrl-Shift-W")
 ("Next tab" "Cmd-Shift-]" "Ctrl-PageDown")
 ("Previous tab" "Cmd-Shift-[" "Ctrl-PageUp")
 ("New window" "Cmd-N" "Ctrl-Shift-N"))
```

The File menu on macOS and Terminal menu on Linux also offer these
commands. On Linux, drag tabs to reorder them or use the × button to
close a tab.

You can also control tabs with Lisp forms at the CCLSH prompt:

```lisp
((lisp-command action)
 ("(tab)" "Open a new tab")
 ("(xtab)" "Close the current tab")
 ("(ntab)" "Switch to the next tab")
 ("(ptab)" "Switch to the previous tab"))
```

These commands work in the CCLSH application on macOS and Linux.

Inside a Lisp expression, TAB completes only function names accessible
in the current package (including inherited functions). For example,
`(nta` followed by TAB becomes `(ntab`; type `)` to finish the call.
Completion inserts no extra space or parentheses. Variables, keywords,
macros and special operators are excluded. Strings and comments are left
alone. Shell commands and paths keep their usual completion outside Lisp
expressions.

### Command regression suite

Run `make check` after every modification. It checks the compiled
shell's builtin commands, pipelines, redirections, scripts, Unicode and
malformed inputs, along with real terminal job control and graphical
tabs/completion. A coverage gate requires a test group for every
registered builtin.

[Test instructions and coverage](tests/COMMAND-TESTS.md) explain each
layer. The [bug-search report](tests/reports/command-suite.md) records
confirmed bugs, fixes found by the command suite. `edit` now opens files
in an external editor.

### Edit a text or source file

```sh
edit notes.md
```

From Lisp, use `(edit "notes.md")`. A new filename lets you create a new
file; `edit` without a filename opens a blank editor.

The shell searches PATH in this order:

1. **Chezweb** (`chezweb`).
2. **Emacs in text mode** (`emacs -nw`).
3. **Neovim** (`nvim`).

If none is installed, it recommends [installing Chezweb](https://github.com/FemtoEmacs/Femto-Emacs/releases/latest).
Spaces and Unicode in filenames are passed directly to the editor. The
editor's exit status is returned to the shell.

The current release is **sbcl-sh-1.39.2**. The command remains `cclsh`.

### How `edit` finds installed editors

For each editor, CCLSH first searches PATH, then the current user's
`~/.local/bin` and the usual system command folders (`/usr/local/bin`,
`/usr/bin`, `/bin`, and `/opt/homebrew/bin` on macOS). On macOS it also
checks `~/Applications` and `/Applications` for Chezweb.app and
Emacs.app. The priority remains Chezweb, then terminal Emacs, then
Neovim.

The home directory is read at runtime for each account. The same
installed CCLSH works for all users; editor lookup uses no developer's
username or source path. Zsh aliases and settings in `.zshrc` are
separate from CCLSH configuration.

### Shared PATH for editors and other programs

PATH is the list of directories searched for executable commands.
CCLSH inherits this environment variable from the process that starts
it and passes it unchanged to its terminal shell. It does not create
an application-specific PATH. To import another shell's configured PATH,
request it with `inherit-path-from-shell` in `~/.cclshrc`, as shown above.
Commands launched by CCLSH inherit its current exported environment.

Lean is the one exception. Lean checks the theorems in `Lean/` that
show cclsh is correct, so `make` looks for the `lean` program, first in
PATH and then in `~/.elan/bin`, where Lean's installer puts it, and
records its folder. When cclsh starts, it appends that folder to PATH,
after every folder you chose, so `lean --run` works in cclsh even when
`.zshrc` does not mention Lean. When `make` does not find Lean, it
prints a warning; install Lean with elan (https://lean-lang.org/install)
and run `make` again.

`.zshrc` and `.bashrc` configure their respective shells. An exported
PATH in a terminal is inherited by programs started from that terminal.
It does not update the already-running Finder or desktop session.
Aliases such as `alias emacs=...` are shell commands, not PATH entries.

Add editor executable directories to your normal shell configuration.
For zsh, edit `~/.zshrc`; for interactive bash, edit `~/.bashrc`:

```sh
export PATH="/full/path/to/chezweb-directory:$PATH"
```

On macOS, Emacs.app's executable directory can also be included:

```sh
export PATH="/Applications/Emacs.app/Contents/MacOS:$PATH"
```

Use directories containing the actual executables. No link is needed.
With `(inherit-path-from-shell "/bin/zsh")` in `~/.cclshrc`, CCLSH reads
the resulting PATH on each startup. Your zsh configuration remains the
place where you maintain that shared list.

#### macOS apps started from Finder

In a terminal whose PATH is configured correctly, run:

```sh
launchctl setenv PATH "$PATH"
```

This shares that PATH with newly launched GUI applications in your login
session. Quit and reopen CCLSH afterward. Existing windows retain their
previous environment. The command affects the current login; use the
following login agent to repeat it automatically after login.

The included agent asks zsh to load the normal login and interactive
configuration, then exports its PATH to the GUI session:

```sh
mkdir -p "$HOME/Library/LaunchAgents"
cp /Applications/CCLSH.app/Contents/Resources/local.session-path.plist "$HOME/Library/LaunchAgents/"
launchctl bootstrap "gui/$(id -u)" "$HOME/Library/LaunchAgents/local.session-path.plist"
```

If your app is in `~/Applications`, use that location in the copy
command. Source checkouts also include the file under `examples/macos`.

If the agent is already loaded, refresh it with:

```sh
launchctl kickstart "gui/$(id -u)/local.session-path"
```

This is a per-user session setting shared by GUI applications. Each
account uses its own shell configuration; no username is embedded in the
agent. Users of bash can replace `/bin/zsh` with `/bin/bash` and
configure bash's login file to load `~/.bashrc`.

#### Linux: terminal and application-menu launches

When you start CCLSH from a terminal, it inherits that terminal shell's
exported PATH. For example, after setting PATH in bash or zsh:

```sh
export PATH="/full/path/to/chezweb-directory:$PATH"
cclsh
```

When you open CCLSH from the application menu, it inherits PATH from
the desktop login session. Changing PATH inside an existing terminal
changes that terminal and its future children; it does not change the
application menu's environment.

To make editor directories available to application-menu launches,
configure the desktop's login environment, then log out and back in.
Many Linux setups read `~/.profile`; the appropriate file depends on
the desktop and login manager. For a setup that reads `~/.profile`,
add the same `export PATH=...` line there. Do not assume that changes
to `.bashrc` or `.zshrc` alone reach desktop applications.

Existing CCLSH windows keep the environment they inherited. Reopen
CCLSH after updating the login session. Each account inherits its own
session environment, so no username or personal editor path needs to
be built into CCLSH.

To inspect PATH in CCLSH, type `(getenv "PATH")`. `type chezweb` and
`type emacs` show which executables PATH finds. `edit` retains its
Chezweb, terminal Emacs, Neovim preference and its standard editor/app
lookup; that lookup does not change PATH.

The generated Mac app stays in `build/apps.noindex/CCLSH.app` so it does
not appear as a second installed application in the launcher. `make
check` unregisters that test copy after it runs. Building also retires
the generated app location used by earlier releases. These steps apply
automatically to every account and leave installed apps in Applications
untouched.
