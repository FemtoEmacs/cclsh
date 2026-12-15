# sbcl-sh-1.22

- `make` creates `~/.cclshrc` when missing, carrying over settings from
  the previous startup file. Existing configurations are preserved.
- Import zsh's configured PATH with
  `(inherit-path-from-shell "/bin/zsh")`; for bash's `.bashrc`, use
  `(inherit-path-from-shell "/bin/bash" :login nil)`.
- Fixed the window closing after PATH import: interactive shells can
  change terminal ownership, which CCLSH now restores before reading.
  Configured-startup PTY and graphical regressions cover this case.
- Mac installation reuses the existing application, archives only a
  known older duplicate, and warns when both versions are preserved.
  `make uninstall-app APPSDIR=...` removes the selected application.
- Added local command recording/replay, the `snippet` command, Lean
  examples and human test instructions. Improved stopped-job handling.

Versioned Linux AMD64/ARM64 installers and Mac Apple Silicon/Intel apps
are included. On either Mac, build with `make`, test with `make check`,
and install with `sudo make install`. Quit and reopen CCLSH afterward.
