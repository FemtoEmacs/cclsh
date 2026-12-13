# cl-ppcre, vendored

CL-PPCRE 2.1.2, Perl-compatible regular expressions in Common Lisp, by
Edmund Weitz (BSD licence: LICENSE in this folder, kept as it came).

- Source: https://github.com/edicl/cl-ppcre, tag v2.1.2, fetched once on
  30 November 2026. The `.lisp` files and the tests are byte for byte the
  release's (`sha256sum *.lisp | sha256sum`:
  ab27d1b7c8569f3e7c4f7087ca569264bfdc8e9efa713dcae6fbf198893dbaf9).
- Left out: docs/, the cl-ppcre-unicode add-on, test/perltest.pl (the Perl
  program that generated test/perltestdata) and test/unicode-tests.lisp.
- Not changed in any way. `../../src/load-ppcre.lisp` compiles and loads
  the files in the order of `cl-ppcre.asd`, without ASDF or Quicklisp;
  `cl-ppcre.asd` stays only as the record of that order.
- To update: replace the files with a newer release's, record the new tag
  and checksum here, and run `make check`.
