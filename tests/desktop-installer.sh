#!/bin/sh
# Smoke-test the portable installer independently of a Linux GUI/runtime.
set -eu
root=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/cclsh-installer.XXXXXX")
trap 'rm -rf "$work"' 0
payload="$work/payload"
mkdir -p "$payload/bin" "$payload/lib/cclsh" "$payload/share/cclsh/licenses" "$payload/share/applications" "$payload/share/icons/hicolor/scalable/apps"
printf '%s\n' '#!/bin/sh' 'echo "installer fixture"' > "$payload/bin/cclsh"
chmod +x "$payload/bin/cclsh"
cp "$payload/bin/cclsh" "$payload/bin/cclsh-terminal"
touch "$payload/lib/cclsh/libcolorlisp-tree-sitter.so"
cp "$root/LICENSE" "$payload/share/cclsh/licenses/"
cp "$root/terminal/linux/cclsh.desktop" "$payload/share/applications/org.femtoemacs.cclsh.desktop"
cp "$root/terminal/linux/org.femtoemacs.cclsh.svg" "$payload/share/icons/hicolor/scalable/apps/"
cp "$root/scripts/install-linux-bundle" "$payload/install.sh"
prefix="$work/prefix with spaces"
sh "$payload/install.sh" "$prefix" > "$work/installer.log"
desktop="$prefix/share/applications/org.femtoemacs.cclsh.desktop"
grep -Fqx "Exec=\"$prefix/bin/cclsh-terminal\"" "$desktop"
grep -Fqx "Icon=$prefix/share/icons/hicolor/scalable/apps/org.femtoemacs.cclsh.svg" "$desktop"
test -x "$prefix/bin/cclsh-terminal"
test -f "$prefix/lib/cclsh/libcolorlisp-tree-sitter.so"
printf 'PASS: portable installer and desktop launcher in a path containing spaces\n'
