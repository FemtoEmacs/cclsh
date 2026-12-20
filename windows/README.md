# CCLSH for Windows

[Download CCLSH sbcl-sh-1.26 — Windows x86-64 portable ZIP](https://github.com/FemtoEmacs/cclsh/releases/download/sbcl-sh-1.26/sbcl-sh-1.26-windows-amd64-portable.zip)

Extract the whole ZIP and open the folder named
`sbcl-sh-1.26-windows-amd64`. Double-click **CCLSH.cmd** there.
SBCL and the syntax library are included. No installer or PATH change
is needed. Close older CCLSH windows before testing this version.

The optional Setup.exe is also built and tested by the workflow.

## What the installer does

- Installs for the current user only, without administrator rights, in
  `%LOCALAPPDATA%\Programs\CCLSH`.
- Adds `CCLSH` to the Start menu and its `bin` folder to the user's PATH,
  so `cclsh` works in a new Command Prompt or PowerShell window.
- Registers an uninstaller in Settings > Apps. Uninstalling removes the
  installed files and the PATH entry, and nothing else.

The installer is unsigned, so Windows may warn about an unknown
publisher.

## How it is built

`.github/workflows/windows.yml` runs on a Windows machine at GitHub:

1. installs the native Windows SBCL and NSIS, the installer compiler;
2. builds the syntax library and `cclsh.exe` with the same scripts that
   `make` uses on macOS and Linux;
3. runs `cclsh.exe --version` and `cclsh.exe -c "(+ 40 2)"`;
4. builds the installer from `windows/installer.nsi`;
5. installs it silently, runs the installed `cclsh` as a new Command
   Prompt would, uninstalls it and checks that the user's PATH is as it
   was;
6. uploads the installer and its SHA256SUMS. After a failure it uploads
   the build logs instead.

`windows/user-path.c` is the small program the installer runs to add
and remove the PATH entry; it comes from Femto-Emacs.

## To run it

On GitHub, open the repository's **Actions** tab, choose **Windows
installer** on the left, then **Run workflow**. Pushing to a branch named
`windows` also starts it. When the run succeeds, the installer is under
**Artifacts** at the bottom of the run's page.

The workflow also records SBCL's actual Windows capabilities in
`windows-probe.log`, included with the failure logs.

## Status

The Windows build uses its own terminal and process backends,
`source/sbcl/win32-terminal.lisp` and `source/sbcl/win32-process.lisp`,
in place of the Unix ones. Native Windows has no termios, process
groups or signals, so each Unix idea takes its nearest console meaning:

```lisp
((unix "termios raw mode")
 (windows "console mode: no line input or echo, virtual-terminal keys"))
((unix "posix_spawn with descriptors 0, 1, 2")
 (windows "CreateProcess with three inheritable handle copies"))
((unix "waitpid in a monitor thread")
 (windows "a monitor thread waits on the process handle"))
((unix "SIGKILL, SIGTERM, SIGINT and the other ending signals")
 (windows "TerminateProcess"))
((unix "Ctrl-Z, SIGTSTP, SIGCONT, bg after a stop")
 (windows "not available: a job cannot be stopped"))
((unix "Ctrl-C reaches only the foreground job")
 (windows "the console sends it to all; CCLSH leaves it to the job"))
((unix "the shared session server, cclshd")
 (windows "not available: it needs Unix sockets"))
```

Commands are found through PATH, separated by `;`, and PATHEXT, so
`git` runs `git.exe`. A pipeline that contains a builtin needs a `cat`
program in PATH, such as the one of Git for Windows.

The Windows runner compiled the shell and passed version, Lisp, builtin,
external-command and exit-status checks. It also installed the package,
ran the installed shell, uninstalled it and verified PATH restoration.
This build uses the Windows console. In Windows Terminal, `(tab)` opens
another CCLSH tab, `(ntab)` selects the next tab, `(ptab)` selects the
previous tab, and `(xtab)` exits the current shell. Windows Terminal's
`wt.exe` must be on PATH.
CCLSH's separate graphical frontend is not included.

## Wine and basic console mode

Wine keeps prompt colours and uses ordinary console line input to avoid
duplicated redraws on
consoles with incomplete VT support. The console echoes and edits your
line; CCLSH executes it after Enter. Live syntax highlighting, completion and CCLSH's interactive
history search require the full line editor on native Windows.

Set `CCLSH_CONSOLE=basic` to request ordinary line input on Windows too.
Set `CCLSH_CONSOLE=vt` to try the full line editor under Wine.

`ls` and `dir` list files and folders without additional programs. Both
accept file or directory names, including quoted names with spaces.
They do not implement Unix ls flags or cmd dir switches.

`pwd` prints the working directory without an external program.
Run `cclsh --version` to see the source commit of the installed build.

## Portable package for testing

[CCLSH sbcl-sh-1.26 — Windows x86-64 portable ZIP](https://github.com/FemtoEmacs/cclsh/releases/download/sbcl-sh-1.26/sbcl-sh-1.26-windows-amd64-portable.zip)

Right-click the ZIP, choose **Extract All**, and use **Browse** to select
**Documents** as the destination. Open the extracted folder containing
**CCLSH.cmd**. Right-click **CCLSH.cmd**, choose **Properties**, and look
at the bottom of the **General** tab. If **Unblock** is shown, select it,
click **Apply**, then click **OK**. Double-click the extracted
**CCLSH.cmd** to start CCLSH. Keep the extracted files together.

Nothing is installed and
PATH is unchanged. The shell executable and syntax library are identical
to those in the tested installer.

Defender has flagged the installer as `Trojan:Win32/Wacatac.B!ml`.
ClamAV found no detections in the installer, extracted files or ZIP.
The Defender finding remains unresolved; let antivirus scan the ZIP
normally. Do not add exclusions to run this test package.

## Included file utilities

The ZIP includes Microsoft coreutils 2026.9.3, verified against the
published archive checksum. Tools include rm, cp, mv, mkdir, rmdir, cat,
grep, head, tail, wc, touch, cut, tr and checksum utilities. Their
licenses, notices and command list are in licenses/windows-coreutils.

These programs are found beside the portable shell when absent from
PATH. PATH itself is unchanged. Windows ls, dir and pwd use the bundled
tools for option support; dir maps to ls. Explicit program paths can
select another executable. Use `coreutils --help` or `rm --help` for help.
