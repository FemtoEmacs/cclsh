# sbcl-sh-1.1

- `edit` finds Chezweb, terminal Emacs and Neovim outside a GUI application's limited PATH.
- Searches each account's runtime home and standard system executable locations. macOS also checks user and system Applications folders, including Emacs.app.
- Preserves Chezweb → Emacs text mode → Neovim priority. Editor lookup never relies on a developer username or source path.
- Tests editor discovery across two home directories in one process, including a home with spaces and per-account Chezweb links.
- The native tab integration test checks selected tabs independently of desktop keyboard focus.

Linux AMD64/ARM64 installers and macOS Apple Silicon/Intel apps are included.
On either Mac architecture: `make`, `make check`, then `sudo make install`.
Prebuilt Mac requirements: Apple Silicon — macOS 26+; Intel — macOS 15+.
The downloaded Mac app is ad-hoc signed and may require approval in Privacy & Security.
