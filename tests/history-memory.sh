#!/bin/sh
# How much memory the history keeps after loading (sbcl-sh-1.39): a
# history of 10,000 commands typed in five folders, in a disposable
# configuration folder, loaded by the cclsh given, with the memory in use
# measured before and after (after a full garbage collection).
#
#   sh tests/history-memory.sh [CCLSH]        (default: build/cclsh)
#
# Run it with the cclsh of 1.38 and of 1.39 to see the difference: 1.38
# kept a copy of the folder's name for every command, 1.39 one per folder.
set -eu
cclsh=${1:-build/cclsh}
[ -x "$cclsh" ] || { echo "no cclsh at $cclsh (make builds build/cclsh)"; exit 2; }
work=$(mktemp -d "${TMPDIR:-/tmp}/cclsh-history-memory.XXXXXX")
trap 'rm -rf "$work"' EXIT HUP INT TERM
mkdir -p "$work/cclsh"
awk 'BEGIN { for (i = 0; i < 10000; i++)
               printf "\"make target-%d\" \"/Users/someone/projects/folder-%d\"\n", i, i % 5 }' > "$work/cclsh/history"
echo "$("$cclsh" --version 2>/dev/null | head -1)"
XDG_CONFIG_HOME="$work" CCLSH_SAFE=1 "$cclsh" -c '(flet ((used () (sb-ext:gc :full t) (sb-kernel:dynamic-usage))) (let ((before (used))) (cclsh::history-load) (format t "history of ~d commands: ~d KB kept after loading~%" (length cclsh::*history*) (round (- (used) before) 1024))) (values))'
