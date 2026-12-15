#!/bin/sh
# Exercise ordinary startup, input and tabs, not the safe-mode bypass.
set -eu
root=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
app=$(CDPATH= cd "$1" && pwd -P)
work=$(mktemp -d "${TMPDIR:-/tmp}/cclsh-configured-gui.XXXXXX")
trap 'rm -rf "$work"' EXIT HUP INT TERM
mkdir -p "$work/home"
printf '(cclsh:inherit-path-from-shell "/bin/zsh")\n' > "$work/home/.cclshrc"
HOME="$work/home" XDG_CONFIG_HOME="$work/home/config" CCLSH_SAFE= \
    sh "$root/scripts/check-macos-app" "$app"
echo 'PASS configured Mac startup: PATH import, typing and tabs keep working'
