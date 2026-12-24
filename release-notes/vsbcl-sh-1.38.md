# sbcl-sh-1.38

- The grey suggestion after the cursor offers only commands typed in
  the current folder. A make target or a relative path from another
  project is no longer suggested. The history file records each
  command's folder; C-p and the up arrow still go through the whole
  history. Commands saved by earlier versions, which have no folder,
  are recalled but not suggested.
- A damaged line in the history file no longer loses the history after
  it. A stray `)`, `#.`, `#+` or unclosed `(` from an interrupted write,
  or a byte that is not UTF-8, used to stop the loading at that point at
  every start. Damaged lines are now skipped, and invalid bytes read as
  U+FFFD.
- `make check` runs seeded random walks over the line editor, the whole
  interactive line loop with changing terminal sizes, quoting of
  completed words and history loading.

- Fixed a job-control timing error on macOS: waiting after terminating
  a stopped job now waits for its final status rather than returning
  an earlier stop notification.
