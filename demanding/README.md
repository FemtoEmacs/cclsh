# Demanding tests for a person at the keyboard

The automated suite (`make check`) cannot press Ctrl-Z at the wrong
moment, look at colors, resize a window or paste a block of Lisp. These
58 cases ask a person to do exactly that, with the backdoor recording
everything, so that Claude or Codex can later read what happened.

## Before you start

- Use an interactive cclsh: the CCLSH app, or `cclsh` in a terminal.
  The app-only cases (A01, A02) need the app.
- Do not set `CCLSH_SAFE=1`: it turns off history, which cases H01-H04
  test.
- Have about 45 minutes. You can stop and continue later with
  `(goto "ID")`.

## Running the suite

Type these at the cclsh prompt:

```
cd ~/cclsh/demanding
source start.sh.lisp
(start)
```

`start.sh.lisp` rebuilds the `sandbox/` folder of test files and shows
the first case. Case B01 turns the backdoor on. Each case says what to
type and what a correct shell shows. Text between backquotes is typed
exactly. After each case type one verdict; the next case then appears:

```lisp
((command                   meaning)
 ("(pass)"                  "the shell did what the case expects")
 ("(fail \"what you saw\")"  "it did not; say what happened instead")
 ("(skip \"why\")"           "you could not try it, e.g. outside the app")
 ("(again)"                 "show the current case again")
 ("(next) / (back)"         "move without giving a verdict")
 ("(goto \"J03\")"           "jump to a case by its id")
 ("(cases)"                 "list all cases with the verdicts so far")
 ("(summary)"               "count the verdicts and save the summary")
 ("cd (*sandbox*)"          "enter the folder of test files"))
```

Put the note of `fail` in double quotes. Write what you saw, not what you
think is wrong, e.g. `(fail "the prompt appeared after abc")`.

## What gets saved

- `results/results-DATE.sexp`: one s-expression per verdict, then the
  summary. Each verdict names the backdoor recording it belongs to.
- `~/.cclsh/recordings/DATE-TIME-PID.sexp`: the backdoor recording.
  Every line typed is there with its status, duration, Lisp output and
  errors. The case markers and verdicts are recorded too, so each
  failure can be matched with the lines typed just before it. Output of
  external programs (`ls`, `vi`, `top`) is not recorded.

The last case, B02, saves the summary and turns the backdoor off. Send
both files to whoever asked you to test. `sandbox/` and `results/` are
generated and ignored by git.

## Areas covered

```lisp
((ids        area)
 ("B01 B02"   "backdoor on and off")
 ("P01-P03"   "prompt, status color, output without a newline")
 ("E01-E07"   "line editor: moving, deleting, Ctrl-C, continuation, Alt-Enter, Ctrl-L")
 ("H01-H04"   "history: Up/Down, search, dim suggestion, history command")
 ("C01-C06"   "Tab completion: spaces, Unicode, directories, grid, Lisp symbols, commands")
 ("K01"       "syntax colors while typing")
 ("X01-X06"   "expansion: ~ and variables, globs, quotes, Lisp values, $? $$, literal |")
 ("L01-L05"   "Lisp: definitions, misspellings, errors, (break), Ctrl-C, &")
 ("F01-F05"   "less, vi, top, colors, terminal input, scripts without #! or permission")
 ("J01-J07"   "jobs: Ctrl-Z, fg, bg, kill, wait, signals, exit with stopped jobs, pipelines")
 ("D01 D02"   "pushd, popd, dirs, implicit cd")
 ("U01-U04"   "type, source, umask, help and commands")
 ("Q01 Q02"   "pipelines that end early, capture and redirection")
 ("N01 R01"   "wide characters and window resizing")
 ("A01 A02"   "app tabs and multi-line paste"))
```

The cases live in `cases.lisp` as data. To add one, copy a case, give it
a new `:id`, and source `start.sh.lisp` again.
