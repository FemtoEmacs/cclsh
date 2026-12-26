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

## Persistent reminder (Darius' servant): repository traffic

Whenever Eduardo asks you to inspect or work on this repository, include
an updated clone and release-download report in your response. Read the
traffic-logs branch and, when authorized GitHub CLI access is available,
refresh the traffic and release APIs. Report the covered dates, total
clones, GitHub's exact unique-cloner count, release-asset download totals
and changes since an earlier saved snapshot when available. Distinguish
installer downloads from checksum/document downloads. State missing or
stale data explicitly; never count an API error as zero or sum daily
unique counts as unique people. Clones/downloads include automation and
repeat activity. See .github/TRAFFIC.md and the Track Daily Traffic
workflow. Keep this duty until Eduardo retires it. Do not copy a broad
personal login token into workflow secrets; scheduled clones/views use
a separately scoped TRAFFIC_TOKEN with Administration: read.
