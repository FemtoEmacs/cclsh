#!/bin/sh
# Regression macos-abort-hint: exit 134 is explained and stays a failure;
# success and other failures pass through without the explanation.
set -eu
root=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d /tmp/cclsh-abort-hint.XXXXXX)
trap 'rm -rf "$work"' 0
mkdir -p "$work/Fake.app/Contents/MacOS"
fake="$work/Fake.app/Contents/MacOS/cclsh-terminal"
try() {
    printf '#!/bin/sh\nexit %s\n' "$1" > "$fake"
    chmod +x "$fake"
    status=0
    CODEX_SANDBOX=seatbelt sh "$root/scripts/check-macos-app" "$work/Fake.app" 2> "$work/err" || status=$?
    test "$status" = "$1" || { echo "FAIL: exit $1 became $status" >&2; exit 1; }
}
try 134
grep -q 'Sandbox: seatbelt' "$work/err" || { echo 'FAIL: abort not explained' >&2; exit 1; }
for code in 0 1; do
    try "$code"
    if grep -q 'Sandbox:' "$work/err"; then echo "FAIL: exit $code blamed on the sandbox" >&2; exit 1; fi
done
echo 'PASS Mac abort hint: exit 134 explained, other results unchanged'
