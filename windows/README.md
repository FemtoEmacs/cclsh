# CCLSH for Windows

Windows users receive one file, `sbcl-sh-1.22-windows-amd64-Setup.exe` (using the current version). They
need no make, compiler, MSYS2, Cygwin or SBCL: GitHub compiles CCLSH and
builds the installer. The scheme follows the Windows installer of
FemtoEmacs/Femto-Emacs (branch `windows`).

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

CCLSH does not yet run on Windows. Its job control uses Unix process
groups, signals, `posix_spawn` and termios; native Windows has Job
Objects, `CreateProcess`, the console API and ConPTY instead. Until a
Windows version of `source/sbcl/process.lisp` and
`source/sbcl/terminal.lisp` exists, the workflow stops at step 2. Each
run then shows, in its uploaded logs, the next thing the port must do.
