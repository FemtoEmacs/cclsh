# How to write a theorem about cclsh

These rules are for generative AI agents, such
as Claude and Codex, that add theorems to this
folder. Each theorem brings evidence that a
feature of cclsh is correct.

## Files

Theorem N about a topic has two files:

- `NN-topic.lean`: the statement, the Lean
  model, the theorem and its proof, and `main`.
- `NN-topic.snippet.lisp`: the Lisp snippet.

Model new files on `01-tab-completion.*`;
README.md explains the scheme to people.

## Size

- At most 100 lines of 50 columns per file.
- Break a long Lean line only inside
  parentheses or brackets, or after an
  operator such as `||`, `++`, `::` or `<;>`,
  and indent the rest further. Lean must read
  the same program as before the break.
- Small proofs are beautiful: prefer the
  shortest proof that Lean accepts.

## 1. The statement, in human language

The file starts with a comment that states the
theorem for a person who does not read Lean:

- Say what the user does and what the shell
  does, with a concrete example.
- Define every term before using it, such as
  "A hidden file is a file whose name starts
  with a dot".
- Never use a name from the code, such as
  completion--escape, in the statement.
- Keep it short. Propose one theorem at a
  time and let Eduardo approve the wording.

## 2. The Lisp snippet

A snippet is a closure, as in Doug Hoyte's Let
Over Lambda: a `let` binds the examples and a
`lambda` closes over them, taking new examples
as optional arguments.

At the cclsh prompt, `snippet FILE` reads it in
the cclsh package, so call cclsh's functions
without `cclsh::`; prints no values; keeps the
last form, the closure, in `*snippet*`; and
calls it. Print one line per example.

The snippet runs inside the user's shell: undo
any change to it, as `03-home-folder` restores
HOME with `unwind-protect`. Choose examples that
show both answers, and the corner cases.

## 3. The Lean model mirrors the Lisp

Copy the logic, and model each update of an
object as a new value:

- One Lean function for each Lisp function,
  with the same branches in the same order.
- Above each Lean function, quote the Lisp
  code it mirrors, as `--` comments.
- A loop becomes recursion; each `setf` or
  `incf` becomes a call with the new values.
- Writes to a stream become the list returned.
- A value read from the environment, such as
  the home folder, becomes an argument.
- A loop whose end Lean cannot see may be a
  `partial def`, as Lisp proves nothing either.
  Then the theorem cannot look inside it.
- Repeat a definition from another file when
  you need it: each file runs on its own.
- Avoid names Lean already has, such as `read`.

`main` prints the same lines as the snippet
(`lean --run NN-topic.lean`). A comment before
it tells the reader to run the snippet and
compare the two outputs.

## 4. The theorem in formal dress

After the model, state the theorem in Lean, so
that it says what the comment of part 1 says,
and prove it. Use Lean 4.30 without Mathlib.

## Before handing the files to Eduardo

- Run the snippet and `lean --run` (or say
  plainly you could not); compare the outputs.
- Check the size rules.
- Back up any file you change in `bkp/`.
