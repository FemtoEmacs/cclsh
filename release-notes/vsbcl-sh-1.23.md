# sbcl-sh-1.23

- Fixed Windows `ls` and `dir` not being visible at the CCLSH-USER prompt.
  Both list files and directories without additional Unix utilities.
- Added builtin `pwd`, including when PATH is empty.
- `(tab)` opens another CCLSH session in Windows Terminal, keeping the
  current directory. `(ntab)` and `(ptab)` switch to the next and previous
  tabs. `(xtab)` exits the current shell. `wt.exe` must be on PATH.
- Wine uses basic console line input to avoid broken per-key redraw.
  `CCLSH_CONSOLE=vt` requests the full editor; basic mode uses the
  console's own editing and does not provide CCLSH completion.
- Windows tests cover real console input in both modes, directory
  commands with PATH cleared, tab launch arguments, and the installed
  executable outside the source tree.
- `cclsh --version` includes the source commit identifying the build.

Download the installer for your platform from the release assets.
For macOS Apple Silicon or Intel source builds, run `make`, `make check`,
and `sudo make install`.
