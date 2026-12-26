# Intel Mac packaging

Antonio Luiz's report tested sbcl-sh-1.38, commit 1d5a9b0, on macOS
15.7.9 x86_64 with SBCL 2.5.3. The shell and syntax library compiled.
All 81 command tests and 200 random walks passed. This is evidence for
that revision, not a completed Intel verification of sbcl-sh-1.39.

## Problems found

The standard build stopped when iconutil rejected the icon set. It
also rejected an icon set extracted from a system icon outside CCLSH.
The report did not identify the cause inside iconutil.

Signing rejected Finder metadata on the generated app. A temporary
copy without extended attributes passed signature verification.

The graphical self-test aborted during NSApplication registration.
A minimal AppKit application also aborted inside an app bundle in the
same environment. The exact environmental restriction remains unknown.

## Packaging changes

The icon generator now renders explicit pixel dimensions and writes
an ICNS container directly. It no longer needs iconutil to encode it.
The regression decodes every embedded PNG and checks its dimensions.

Before signing a generated bundle, the builder removes FinderInfo and
ResourceFork attributes. It preserves other attributes. The regression
adds those two attributes to a disposable copy, signs it and verifies
the result. It never changes an installed application.

## The graphical abort

The likely cause is the sandbox Codex uses to run commands. It denies
everything not listed, and its rules (openai/codex, 2c3aa99) list no
access to the macOS window server. An app that cannot register with
macOS is aborted in _RegisterApplication. This has not been confirmed
on Antonio's Mac: his report does not say how commands were run.

The Intel job passed on GitHub for sbcl-sh-1.36 (SBCL macOS build, run
44), including the graphical self-test. Later changes to the window
code do not touch application registration.

The check now explains exit 134 and still fails. The regression is
`tests/macos-abort-hint.sh`.

## The GitHub failures of 1.38 and 1.39

The Intel jobs of the installer runs 35 and 36 never started. GitHub
reported: "The job was not acquired by Runner of type hosted". No CCLSH
test ran in them.

## Intel verification still required

Use Terminal.app on an Intel Mac, not an agent and not ssh. Keep the
checkout outside synchronized folders and run:

```sh
sh scripts/package-macos
```

It runs `make check` and creates the ZIP and its checksum in `dist`
only if every test passes.

The full check includes the icon, metadata/signing, window, keyboard,
tabs and terminal tests. Record the commit, macOS and SBCL versions.
Do not count the earlier shell tests as a passing graphical app test.

One Intel architecture build is sufficient unless further testing shows
an OS or CPU compatibility split. Terminal-only and graphical packages
would serve different uses; they are not two Intel hardware variants.
