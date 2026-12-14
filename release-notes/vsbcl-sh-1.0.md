# sbcl-sh-1.0

- Linux AMD64 and ARM64 installers and portable bundles, with tabs and function-only Lisp completion.
- Standalone macOS apps for Apple Silicon and Intel. Build either with `make`; verify with `make check`; install system-wide with `sudo make install`.
- `edit FILE` opens Chezweb when available, otherwise Emacs in text mode, then Neovim. If none is installed, it recommends Chezweb.
- Comprehensive command regressions are part of `make check`, including real terminal job control and graphical tab/completion tests.
- Fixed NUL truncation in environment variables and process arguments, stopped-job continuation hangs, and execution of unfinished shell quotes.

The shell command remains `cclsh`. Future releases are sbcl-sh-1.1, sbcl-sh-1.2, and so on.
Prebuilt macOS requirements: Apple Silicon — macOS 26+; Intel — macOS 15+.
The downloaded Mac app is ad-hoc signed and may need approval in System Settings → Privacy & Security.
