# Theorems about cclsh

Each file in this folder brings evidence that one feature of cclsh is
correct. A theorem has three parts, and every part can be run or
checked:

1. **The statement**, in plain words, at the top of `NN-topic.lean`. For
   example, Theorem 1: when the user presses Tab on a file name, the
   command receives the original name as one argument.
2. **The Lean model and its proof**, in the same file. The model mirrors
   the Lisp functions that cclsh really runs, branch by branch, and Lean
   checks the proof.
3. **The Lisp snippet**, `NN-topic.snippet.lisp`, which gives a few
   examples to those real cclsh functions.

## Running a theorem

`make` in the repository looks for Lean and puts its folder in cclsh's
PATH; it warns when Lean is not installed.

In a terminal, in this folder:

    lean --run 01-tab-completion.lean

Lean checks the proof, then prints the examples. At the cclsh prompt, in
the same folder:

    snippet 01-tab-completion.snippet.lisp

cclsh prints the same examples, computed by its own code. When both
outputs are the same, the model gives the same answers as the program it
mirrors. From a terminal, the snippet also runs with

    cclsh -c 'snippet 01-tab-completion.snippet.lisp'

## Why the model mirrors the program

A program has two parts: its logic, and the selectors, constructors and
procedures that update objects in place. The Lean model copies the logic
and replaces each update by a new value: a loop becomes recursion, each
`incf` or `setf` becomes a call with the new value, and what a function
writes to a stream becomes the list it returns. A model that is not a
mirror proves something about another program, and has no meaning for
cclsh.

## Snippets are closures

The snippets follow Doug Hoyte's *Let Over Lambda* (2008,
https://letoverlambda.com), whose title names the idea: a `let` holds
the data, and a `lambda` inside it closes over that data. The result, a
closure, is an object that carries its own variables:

    (let ((names (list "notes.txt" "a b")))
      (lambda (&optional (names names))
        (dolist (name names)
          (format t "~a~%"
                  (completion--escape name)))))

The `snippet` command of cclsh reads such a file inside the running
shell:

- The forms are read in cclsh's own package, so the snippet calls
  `completion--escape` directly, as cclsh's code does.
- They run in the shell's environment: its folder, variables, jobs and
  definitions.
- Values are not printed; only what the snippet writes appears.
- The value of the last form, the closure, is kept in `*snippet*` and
  called once.

The closure stays alive after the examples are printed. To try another
name, call it again:

    (funcall *snippet* '("my*file"))

A student can explore each theorem this way, with the same code and data
the snippet used.

## The theorems

```lisp
((file              statement)
 ("01-tab-completion"
  "Tab escapes a file name; removing the added
   backslashes gives back the name")
 ("02-hidden-files"
  "a glob pattern that does not start with a dot
   never matches a hidden file")
 ("03-home-folder"
  "what Tab writes for a file name is never
   changed by the ~ of the home folder")
 ("04-no-glob"
  "what Tab writes for a file name is never a
   glob pattern"))
```

`AGENTS.md` tells AI assistants how to add a theorem.
