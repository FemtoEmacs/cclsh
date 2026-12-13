#!/bin/sh
# Exercise the saved executable rather than invoking a Lisp implementation.
set -eu
shell=$1
root=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/cclsh-standalone.XXXXXX")
trap 'rm -rf "$work"' 0
work=$(CDPATH= cd "$work" && pwd -P)
mkdir "$work/home"
export HOME="$work/home" CCLSH_SAFE=1
export XDG_CONFIG_HOME="$HOME/config" XDG_DATA_HOME="$HOME/data" XDG_CACHE_HOME="$HOME/cache"
cd "$root"
count=0
expect() {
    expected=$1; shift
    actual=$("$shell" "$@")
    test "$actual" = "$expected" || { printf 'FAIL: expected <%s>, got <%s>\n' "$expected" "$actual" >&2; exit 1; }
    count=$((count + 1))
}
case $("$shell" --version) in *'(SBCL '*) ;; *) echo 'FAIL: not SBCL' >&2; exit 1;; esac
expect 42 -c '(+ 40 2)'
expect T -c '(not (null (colorlisp:highlight-spans "(+ 1 2)" :language :common-lisp)))'
expect sbcl-cclsh-ok -c 'echo sbcl-cclsh-ok'
expect 'Lisp result:  42' -c 'echo "Lisp result: " (+ 20 22)'
expect 'cba
0' -c '(pipe (echo "abc") (rev))'
expect 'builtin
0' -c '(progn (defcommand emit () (write-line "builtin")) (pipe (emit) (cat)))'
expect 'OK: word
0' -c '(let ((prefix "OK")) (pipe (echo word) (:lisp (format t "~a: ~a~%" prefix (read-line)))))'
expect '__SBCL_ARGV__("tests/sbcl-argv.sh.lisp" "--batch" "-R" "report")__' tests/sbcl-argv.sh.lisp --batch -R report
expect 'ação β 医 😀' -c 'echo "ação β 医 😀"'
expect 'one two' -c 'echo "one two"'
"${CC:-cc}" -std=c99 -Wall -Wextra -Werror "$root/tests/child-signals.c" -o "$work/child-signals"
expect default-child-signals -c "$work/child-signals"
expect compat-ok -c '(let ((p (ccl:run-program "/bin/sh" (list "-c" "printf compat-ok") :output :stream))) (write-string (read-line (ccl:external-process-output-stream p))) (assert (equal (multiple-value-list (ccl:external-process-status p)) (list :exited 0))) (values))'
touch "$work/target"
ln -s target "$work/alias"
expect "$work/alias" -c "(progn (write-line (first (glob \"$work/ali*\"))) (values))"
# The caller's directory/environment must replace the saved build state.
actual=$(cd "$work" && "$shell" -c pwd)
test "$actual" = "$(CDPATH= cd "$work" && pwd -P)" || { echo 'FAIL: saved build directory leaked' >&2; exit 1; }
test "$(env CCLSH_REVIEW_TOKEN=runtime "$shell" -c '(getenv "CCLSH_REVIEW_TOKEN")')" = '"runtime"'
printf 'echo from-stdin\n' | "$shell" > "$work/stdin.out"
grep -q from-stdin "$work/stdin.out"
if "$shell" -c '/usr/bin/false'; then echo 'FAIL: lost child exit status' >&2; exit 1; fi
if "$shell" -c '(error "intentional-test-error")' > "$work/error.out" 2>&1; then echo 'FAIL: Lisp error returned success' >&2; exit 1; fi
# End users need neither SBCL nor source/Quicklisp on their PATH.
test "$(env -i HOME="$HOME" PATH=/usr/bin:/bin CCLSH_SAFE=1 "$shell" -c '(+ 21 21)')" = 42
printf 'PASS: %s exact-output checks plus exit status, runtime environment, cwd, stdin and clean-home startup\n' "$count"
