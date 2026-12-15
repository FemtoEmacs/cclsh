;;; Demanding cases for a person testing cclsh with the backdoor on.
;;;
;;; Each case is a property list:
;;;   :id      short name used by (goto "ID")
;;;   :area    what part of the shell it exercises
;;;   :where   :any, or :app for the CCLSH terminal application only
;;;   :title   one line
;;;   :do      the steps; text inside `...` is typed exactly, then Enter
;;;            unless the step says otherwise
;;;   :expect  what a correct shell shows
;;;
;;; start.sh.lisp reads this file; it is data, never evaluated.

((:id "B01" :area "backdoor" :where :any
  :title "Turn the backdoor on"
  :do ("Type `(backdoor)`.")
  :expect ("A yellow line: backdoor: on, recording to .../.cclsh/recordings/....sexp"
           "Then 0 on its own line."
           "If it was already on: backdoor: already recording to ..."))

 (:id "P01" :area "prompt" :where :any
  :title "The prompt"
  :do ("Look at the prompt.")
  :expect ("(CCLSH-USER) in magenta, the directory in green, then a gray $."
           "Your home directory is shown as ~, e.g. ~/cclsh/demanding."))

 (:id "P02" :area "prompt" :where :any
  :title "A failing command turns the $ red"
  :do ("Type `/usr/bin/false`."
       "Look at the $ of the new prompt."
       "Type `echo $?`."
       "Type `/usr/bin/true` and look at the $ again.")
  :expect ("After false the $ is red."
           "echo $? prints 1."
           "After true the $ is gray again."))

 (:id "P03" :area "prompt" :where :any
  :title "Output without a final newline"
  :do ("Type `printf abc`.")
  :expect ("abc, followed by a small reverse-video ⏎ mark."
           "The next prompt starts on a new line, not after abc."))

 (:id "E01" :area "line editor" :where :any
  :title "Moving and inserting inside a line"
  :do ("Type `echo hello world` but do not press Enter."
       "Press Home (or Ctrl-A), then Right arrow 5 times."
       "Type `big ` (with the space), then press Enter.")
  :expect ("The cursor moves to the start, then to just after echo."
           "The shell prints: big hello world"))

 (:id "E02" :area "line editor" :where :any
  :title "Deleting words and lines"
  :do ("Type `echo one two three` without Enter."
       "Press Ctrl-W once."
       "Press Ctrl-U."
       "Type `echo kept` and press Enter.")
  :expect ("Ctrl-W removes three; echo one two remains."
           "Ctrl-U empties the line."
           "The shell prints: kept"))

 (:id "E03" :area "line editor" :where :any
  :title "Ctrl-C abandons a line"
  :do ("Type `echo should not run` without Enter."
       "Press Ctrl-C."
       "Type `echo $?`.")
  :expect ("Nothing is printed for the abandoned line; a new prompt appears."
           "echo $? prints 130."))

 (:id "E04" :area "line editor" :where :any
  :title "An unfinished Lisp form continues"
  :do ("Type `(+ 1` and press Enter."
       "At the ... prompt type `2)` and press Enter.")
  :expect ("A grey ... continuation prompt appears after the first line."
           "The result 3 is printed."))

 (:id "E05" :area "line editor" :where :any
  :title "An unfinished quote continues"
  :do ("Type `echo \"abc` and press Enter."
       "At the ... prompt type `def\"` and press Enter.")
  :expect ("A ... continuation prompt appears."
           "Two lines are printed: abc and def."))

 (:id "E06" :area "line editor" :where :any
  :title "Inserting a newline without submitting"
  :do ("Type `(list 1`, then press Alt-Enter (Option-Enter on a Mac; in some terminals Esc then Enter)."
       "Type `2)` and press Enter.")
  :expect ("The first key starts a second line inside the same input."
           "The result (1 2) is printed."
           "If your terminal sends no Alt-Enter, (skip \"no Alt-Enter\")."))

 (:id "E07" :area "line editor" :where :any
  :title "Clearing the screen"
  :do ("Press Ctrl-L at an empty prompt.")
  :expect ("The screen clears and the prompt is at the top."))

 (:id "H01" :area "history" :where :any
  :title "Walking the history"
  :do ("Type `echo history-one`, then `echo history-two`."
       "Press Up once, then Up again."
       "Press Down twice.")
  :expect ("Up shows echo history-two, then echo history-one."
           "Down returns through history-two to an empty line."
           "History is not kept when CCLSH_SAFE=1 is set; then (skip \"safe mode\")."))

 (:id "H02" :area "history" :where :any
  :title "Searching the history with Up"
  :do ("Type `ory-o` without Enter, then press Up.")
  :expect ("The line becomes echo history-one (the newest entry containing ory-o).")
  )

 (:id "H03" :area "history" :where :any
  :title "The dim suggestion"
  :do ("Press Ctrl-U, then type `echo hist` slowly."
       "Press Right arrow at the end of the line, then Enter.")
  :expect ("While typing, the rest of echo history-two appears in dim text."
           "Right accepts it; the shell prints history-two."))

 (:id "H04" :area "history" :where :any
  :title "The history command"
  :do ("Type `history 3`.")
  :expect ("Three numbered entries, the last being history 3 itself or the line before it."))

 (:id "C01" :area "completion" :where :any
  :title "Completing a file name with spaces"
  :do ("Type `cd (*sandbox*)` to enter the test folder."
       "Type `cat file` and press Tab, then Enter.")
  :expect ("Tab turns the word into file\\ with\\ spaces.txt."
           "cat prints: spaces ok"))

 (:id "C02" :area "completion" :where :any
  :title "Completing accented and Japanese names"
  :do ("Type `cat a` and press Tab, then Enter."
       "Type `cat 日` and press Tab, then Enter.")
  :expect ("The first becomes ação.txt and prints: acentos ok"
           "The second becomes 日本語.txt and prints: nihongo ok"))

 (:id "C03" :area "completion" :where :any
  :title "A directory alone changes into it"
  :do ("Type `cd (*sandbox*)`, then type `./dir` and press Tab."
       "Press Enter."
       "Type `cd -`.")
  :expect ("Tab gives ./dir\\ one/ in cyan."
           "Enter changes into it; the prompt ends in /sandbox/dir one."
           "cd - prints the sandbox path and goes back."))

 (:id "C04" :area "completion" :where :any
  :title "The candidate grid"
  :do ("Type `cat d` and press Tab twice."
       "Move with the arrow keys, then press Escape."
       "Press Ctrl-U.")
  :expect ("A grid with data.txt, deep/ and dir one/ appears."
           "Arrows move the highlight; Escape puts back cat d."))

 (:id "C05" :area "completion" :where :any
  :title "Completing Lisp symbols"
  :do ("Type `(mapc` and press Tab twice."
       "Choose mapcar with the arrows and press Enter or Tab to insert it."
       "Complete the line as `(mapcar #'1+ '(1 2))` and press Enter.")
  :expect ("The grid offers mapc, mapcan, mapcar and mapcon (possibly more)."
           "The result (2 3) is printed."))

 (:id "C06" :area "completion" :where :any
  :title "Completing a command name"
  :do ("Type `rehas` and press Tab, then Enter.")
  :expect ("The word becomes rehash; Enter prints nothing and the $ stays gray."))

 (:id "K01" :area "highlighting" :where :any
  :title "Colors while typing"
  :do ("Without pressing Enter, type `ls`, look, then continue `ls \"x\" $HOME nosuchprog`."
       "Press Ctrl-U, type `nosuchprog`, look, press Ctrl-U, type `cd`, look, press Ctrl-U.")
  :expect ("ls is green, \"x\" yellow, $HOME magenta."
           "nosuchprog alone at the start is red; cd is cyan."))

 (:id "X01" :area "expansion" :where :any
  :title "Home and variables"
  :do ("Type `echo ~ $HOME ${HOME}`.")
  :expect ("Your home directory three times."))

 (:id "X02" :area "expansion" :where :any
  :title "Globs"
  :do ("Type `cd (*sandbox*)`."
       "Type `echo *.txt`."
       "Type `echo *.zzz`.")
  :expect ("A sorted list of the .txt files, including file with spaces.txt."
           "*.zzz printed literally, since nothing matches."))

 (:id "X03" :area "expansion" :where :any
  :title "Quotes and escapes"
  :do ("Type `echo \"a  b\" 'c $HOME' d\\ e`.")
  :expect ("Exactly: a  b c $HOME d e (two spaces between a and b)."))

 (:id "X04" :area "expansion" :where :any
  :title "Lisp values inside a command"
  :do ("Type `echo (+ 1 2) (list \"x\" \"y\") (getenv 'missing)`.")
  :expect ("Exactly: 3 x y (a list splices into words, NIL vanishes).")
  )

 (:id "X05" :area "expansion" :where :any
  :title "Status and process id"
  :do ("Type `echo $$`, then `ls /nonexistent`, then `echo $?`.")
  :expect ("echo $$ prints a number."
           "ls complains; echo $? prints a non-zero number (1 or 2)."))

 (:id "X06" :area "expansion" :where :any
  :title "No pipes in command lines"
  :do ("Type `echo a | b`.")
  :expect ("It prints a | b: the | is just an argument."))

 (:id "L01" :area "Lisp" :where :any
  :title "Defining and calling a function"
  :do ("Type `(defun sq (x) (* x x))`."
       "Type `(sq 12)`, then `(* 2 *)`.")
  :expect ("SQ, then 144, then 288 (* is the last value)."))

 (:id "L02" :area "Lisp" :where :any
  :title "A misspelt function"
  :do ("Type `(sqq 3)`.")
  :expect ("Red: cclsh: undefined function sqq. Nothing else runs."
           "Then type `(sqr` and press Tab: sqrt is offered; press Ctrl-U."))

 (:id "L03" :area "Lisp" :where :any
  :title "Errors and break do not kill the shell"
  :do ("Type `(error \"boom\")`."
       "Type `(break)`."
       "Type `(+ 1 1)`.")
  :expect ("Red cclsh: boom; red cclsh: break."
           "No backtrace; the shell still prints 2."))

 (:id "L04" :area "Lisp" :where :any
  :title "Interrupting a long evaluation"
  :do ("Type `(loop)`; wait two seconds; press Ctrl-C."
       "Type `echo $?`.")
  :expect ("Red cclsh: interrupted, then a prompt."
           "echo $? prints 130."))

 (:id "L05" :area "Lisp" :where :any
  :title "Lisp cannot go to the background"
  :do ("Type `(write-line \"ran\") &`.")
  :expect ("Red cclsh: cannot background a Lisp form. The word ran is NOT printed."))

 (:id "F01" :area "full-screen programs" :where :any
  :title "A pager"
  :do ("Type `cd (*sandbox*)`, then `less big.txt`."
       "Scroll with Space and arrows; press q.")
  :expect ("less fills the screen; scrolling works."
           "After q the prompt returns cleanly, with no garbage."))

 (:id "F02" :area "full-screen programs" :where :any
  :title "An editor"
  :do ("Type `vi notes.txt`; press i, type `hello from vi`, press Esc, type `:wq` and Enter."
       "Type `cat notes.txt`.")
  :expect ("vi works normally, including arrow keys."
           "cat prints: hello from vi"))

 (:id "F03" :area "full-screen programs" :where :any
  :title "top, then a window resize"
  :do ("Type `top`; while it runs, make the window narrower and wider; press q.")
  :expect ("top redraws to the new size; after q the prompt is clean."))

 (:id "F04" :area "external programs" :where :any
  :title "Colors and terminal input"
  :do ("Type `./colors.sh`."
       "Type `./reader.sh`, type `banana` and press Enter.")
  :expect ("red, green and blue in their colors."
           "reader.sh asks, then prints: you typed: banana"))

 (:id "F05" :area "external programs" :where :any
  :title "Scripts without #! and without permission"
  :do ("Type `./noshebang`."
       "Type `./notexec.sh`, then `echo $?`.")
  :expect ("ran by sh"
           "Red cclsh: permission denied: ./notexec.sh, then 126."))

 (:id "J01" :area "jobs" :where :any
  :title "Ctrl-Z and fg"
  :do ("Type `./slow.sh`; after a few ticks press Ctrl-Z."
       "Type `jobs`."
       "Type `fg`; after a few ticks press Ctrl-C.")
  :expect ("Ctrl-Z prints [1]+  Stopped  ./slow.sh and a prompt."
           "jobs lists it as Stopped."
           "fg prints ./slow.sh and the ticks continue; Ctrl-C ends it."))

 (:id "J02" :area "jobs" :where :any
  :title "bg and kill"
  :do ("Type `./slow.sh`, press Ctrl-Z, then type `bg`."
       "While ticks appear, type `jobs` (typing works while output arrives)."
       "Type `kill %1`, then press Enter on an empty line.")
  :expect ("bg prints [1]+ ./slow.sh & and the ticks continue in the background."
           "jobs shows Running."
           "The ticks stop; a [1]+ Terminated notice appears before a prompt."))

 (:id "J03" :area "jobs" :where :any
  :title "wait"
  :do ("Type `sleep 3 &`."
       "Type `wait` immediately.")
  :expect ("[1] and a number after sleep 3 &."
           "wait returns after about three seconds; jobs is then empty."))

 (:id "J04" :area "jobs" :where :any
  :title "Ctrl-C during wait"
  :do ("Type `sleep 60 &`, then `wait`; after two seconds press Ctrl-C."
       "Type `jobs`, then `kill %1`.")
  :expect ("Red cclsh: interrupted; the job is still Running."
           "kill %1 ends it."))

 (:id "J05" :area "jobs" :where :any
  :title "Signals by name"
  :do ("Type `sleep 60 &`, then `kill -STOP %1`, then `jobs`."
       "Type `kill -CONT %1`, then `jobs`."
       "Type `kill -9 %1`, then press Enter on an empty line."
       "Type `kill -l`.")
  :expect ("Stopped after STOP, Running after CONT."
           "A Killed notice after -9."
           "kill -l lists HUP INT QUIT ... TERM ..."))

 (:id "J06" :area "jobs" :where :any
  :title "Leaving with a stopped job"
  :do ("Type `sleep 60`, press Ctrl-Z."
       "Type `exit`."
       "Type `kill %1`, then press Enter on an empty line.")
  :expect ("exit prints red cclsh: there are stopped jobs and the shell stays."
           "kill ends the job; the shell is still running."))

 (:id "J07" :area "jobs" :where :any
  :title "Stopping a pipeline"
  :do ("Type `cd (*sandbox*)`."
       "Type `(pipe (sh \"slow.sh\") (cat))`; press Ctrl-Z after a few ticks."
       "Type `fg`, then press Ctrl-C.")
  :expect ("Ctrl-Z prints [1]+  Stopped  sh slow.sh | cat, then 148."
           "The whole pipeline stops as one job; jobs would list it once."
           "fg resumes the ticks; Ctrl-C ends both programs."))

 (:id "D01" :area "directories" :where :any
  :title "The directory stack"
  :do ("Type `cd (*sandbox*)`, then `pushd /tmp`, then `pushd /usr`."
       "Type `dirs -v`, then `popd`, then `popd`.")
  :expect ("Each pushd prints the stack, newest first."
           "dirs -v numbers /usr, /tmp and the sandbox."
           "The two popd return to /tmp, then to the sandbox."))

 (:id "D02" :area "directories" :where :any
  :title "Implicit cd"
  :do ("Type `cd (*sandbox*)`, then `deep/a/b/`, then `..`, then `cd -`.")
  :expect ("The prompt follows: .../deep/a/b, .../deep/a, then back to .../deep/a/b."))

 (:id "U01" :area "builtins" :where :any
  :title "type"
  :do ("Type `type ls cd mapcar type nosuchprog`.")
  :expect ("ls is /bin/ls (or similar); cd is a shell builtin; mapcar is a Lisp function;"
           "type is a shell builtin; a red type: nosuchprog: not found."))

 (:id "U02" :area "builtins" :where :any
  :title "source"
  :do ("Type `cd (*sandbox*)`, then `source setvars.sh.lisp`."
       "Type `echo $DEMO_VAR`, then `(demo-double 21)`.")
  :expect ("The prompt is now in sandbox/deep."
           "yes, then 42."))

 (:id "U03" :area "builtins" :where :any
  :title "umask"
  :do ("Type `cd (*sandbox*)`, `umask`, `umask 077`, `touch secret.txt`, `ls -l secret.txt`."
       "Type `umask 022` to restore it.")
  :expect ("umask first prints four octal digits such as 0022."
           "secret.txt is -rw------- ."
           "In the CCLSH app's tabs umask is refused; then (skip \"app tab\")."))

 (:id "U04" :area "builtins" :where :any
  :title "Help"
  :do ("Type `help`, then `help jobs`, then `commands`.")
  :expect ("Readable text without broken lines or control codes; commands lists"
           "backdoor, kill, wait, pushd, type, source and the others."))

 (:id "Q01" :area "pipelines" :where :any
  :title "A pipeline that ends early"
  :do ("Type `(pipe (yes) (head \"-3\"))`.")
  :expect ("y, y, y and 0, with no Broken pipe message."))

 (:id "Q02" :area "pipelines" :where :any
  :title "Capture and redirection"
  :do ("Type `cd (*sandbox*)`."
       "Type `(pipe (:lisp (format t \"b~%a~%\")) (sort) (to \"sorted.txt\"))`."
       "Type `cat sorted.txt`, then `(capture (cat \"sorted.txt\"))`.")
  :expect ("cat prints a, then b."
           "capture prints the same text as one quoted Lisp string over two lines, then 0."))

 (:id "N01" :area "Unicode" :where :any
  :title "Editing wide characters"
  :do ("Type `echo ação 日本語 😀` without Enter."
       "Press Left four times, Backspace once, then End and Enter.")
  :expect ("The cursor moves one character at a time and stays aligned."
           "The output is what the line showed before Enter."))

 (:id "R01" :area "terminal" :where :any
  :title "Resizing at the prompt"
  :do ("Type a very long line such as `echo` followed by 200 x's, without Enter."
       "Make the window narrower and wider; press Ctrl-U.")
  :expect ("The line wraps and rewraps without duplicated prompts or junk."))

 (:id "A01" :area "app tabs" :where :app
  :title "Tabs from Lisp"
  :do ("Type `(tab)`; in the new tab type `(ptab)`; then `(ntab)`; then `(xtab)`.")
  :expect ("A new tab opens; ptab and ntab switch between them; xtab closes the second."
           "Outside the CCLSH app these report that they need the app; then (skip \"not app\")."))

 (:id "A02" :area "app tabs" :where :app
  :title "Pasting several lines"
  :do ("Copy these three lines from a text editor and paste them at the prompt:"
       "  (defun tri (n)"
       "    (* n (1+ n) 1/2))"
       "  (tri 10)")
  :expect ("The definition and the call run; the last value printed is 55."))

 (:id "B02" :area "backdoor" :where :any
  :title "Turn the backdoor off"
  :do ("Type `(summary)` to save the results."
       "Type `(backdoor)`.")
  :expect ("A yellow line: backdoor: off, N lines recorded in ....sexp"
           "Send that .sexp file and the results file to whoever asked you to test.")))
