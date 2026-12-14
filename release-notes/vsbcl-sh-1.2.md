# sbcl-sh-1.2

- Expanded command suite, including debugger handling, scripts, signals,
  execution errors, directory stacks and the new shell commands.
- Added `kill`, `wait`, `pushd`, `popd`, `dirs`, `type`, `source`, `.`,
  `history`, `umask`, `$?` and `$$`.
- Fixed debugger entry quitting the shell, invalid exit arguments,
  background markers running Lisp forms, joined lines in `-c`, scripts
  consuming their own text as input, inherited SIGPIPE handling, and
  execution errors for files without a shebang or execute permission.
- Clear incomplete-Lisp and Ctrl-C messages. Reviewed and corrected
  `kill -CONT` bookkeeping and strict `kill -l` argument parsing.
- Recorded the user's earlier output, standalone-terminal and tab
  findings, plus Codex's NUL, job-resume and unfinished-quote findings.
- Project Markdown tables use fenced Lisp S-expressions.

Linux AMD64/ARM64 installers and macOS Apple Silicon/Intel apps are
included. On either Mac: `make`, `make check`, `sudo make install`.
Prebuilt Mac requirements: Apple Silicon — macOS 26+; Intel — macOS 15+.
The downloaded Mac app is ad-hoc signed and may need approval in Privacy
& Security.
