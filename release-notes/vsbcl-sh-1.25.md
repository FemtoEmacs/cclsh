# sbcl-sh-1.25

- Windows ZIP, extracted folder and runtime version now all say 1.25,
  making the corrected build distinct from earlier 1.23 packages.
- Fixed TAB completion inserting a full Windows path twice. Directory
  entries now keep only their basename, and candidates use forward
  slashes on Windows. Paths with spaces and hidden folders are covered.
- Fixed completion searching the startup directory after cd. File
  lookup now uses the shell's current directory.
- Retained the Windows ls, dir and pwd builtins, Windows Terminal tab
  commands and coloured Wine prompts.
- Fixed Mac Lisp tab commands depending on which app had keyboard focus.
- Windows CI now creates the portable ZIP and tests the extracted
  launcher, version, commands and path completion outside the repository.

Download the Windows ZIP and extract all of it. Open the
sbcl-sh-1.25-windows-amd64 folder and double-click CCLSH.cmd. The README
explains extraction into a folder in your own Documents directory.
Wine basic input still does not provide live TAB completion.

Linux AMD64/ARM64 installers and Mac Apple Silicon/Intel builds use the
same version. On either Mac, run make, make check and sudo make install.
