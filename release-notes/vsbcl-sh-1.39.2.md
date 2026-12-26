# sbcl-sh-1.39.2

- Mac icons are generated directly, with exact pixel dimensions, without
  depending on iconutil's encoder.
- Signing removes Finder metadata that can prevent a generated app from
  being signed. Regression tests cover both packaging fixes.
- A graphical abort now reports possible sandbox/session restrictions
  while preserving the failing exit status.
- Run `sh scripts/package-macos` in Terminal.app to build, test and
  package the app. It checks the architecture and unpacked ZIP before
  producing the archive and its checksum.
- A separate workflow can build and publish one Mac architecture without
  waiting for Windows, Linux or the other Mac architecture.

Intel graphical verification is pending a native Intel desktop test.
The earlier Intel report tested 1.38; it does not verify this release.
