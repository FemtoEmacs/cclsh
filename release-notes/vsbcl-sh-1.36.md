# sbcl-sh-1.36

- The macOS app gives programs a UTF-8 locale (`LANG=en_US.UTF-8`)
  when opened from the Dock or Finder, so editors such as Chezweb show
  curly quotes and other non-ASCII text correctly. A locale you set
  yourself is kept.
- C-/ and C-_ send undo (0x1F) in the macOS app, as in iTerm.
- The left and right arrow keys no longer beep in the macOS app.
- New command `screen-reader` (or `(screen-reader)`) turns the macOS
  app's screen-reader mode on, so VoiceOver can read the terminal and
  macOS gives its audio feedback; `screen-reader off` turns it off.
  See `help screen-reader` and `help editing`.
