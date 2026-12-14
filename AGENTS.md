# CCLSH agent notes

## Releases

Every future version tag must have a concise, user-facing patch-note
file at `release-notes/v<version>.md`. The release workflow publishes
that file as the GitHub release body. Do not add notes retroactively to
a release that is already published.

## Required verification

After every change to CCLSH (including tests, build rules and
documentation), run `make check`. Fix failures before reporting the
change complete. Do not replace it with a smaller selection of tests.
Add a named regression for each confirmed bug and keep the builtin
command coverage gate current.

## Markdown format

Use the style of `tests/reports/bugs-found.md`: short paragraphs wrapped
at about 72 columns, clear headings and fenced `lisp` S-expressions for
all tables. Do not write Markdown pipe tables. Keep download links as
ordinary Markdown links outside code fences. Preserve third-party
vendored documents and already-published release notes.
