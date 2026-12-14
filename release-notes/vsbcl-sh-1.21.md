# sbcl-sh-1.21

- Native Mac terminal sessions preserve the inherited PATH unchanged.
  The README explains sharing the normal zsh/bash PATH with GUI apps,
  including a generic macOS login agent using the user's zsh settings.
- No separate PATH configuration in CCLSH is required. Editor lookup
  keeps Chezweb, terminal Emacs and Neovim in that order.
- Generated Mac apps are built under `.noindex` and unregistered after
  graphical tests. Old generated copies are retired automatically.
- Added a real PTY regression for exact PATH inheritance, including
  spaces, empty PATH and unset PATH.

Linux AMD64/ARM64 installers and macOS Apple Silicon/Intel apps are
included. On either Mac: `make`, `make check`, `sudo make install`.
Prebuilt Mac requirements: Apple Silicon — macOS 26+; Intel — macOS 15+.
The downloaded Mac app is ad-hoc signed and may need approval in Privacy
& Security.
