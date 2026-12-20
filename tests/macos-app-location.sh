#!/bin/sh
# Repeat the install destination decision and check actual app copy counts.
set -eu
root=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d /tmp/cclsh-install-location.XXXXXX)
mv "$work" "$work.noindex"
work="$work.noindex"
trap 'rm -rf "$work"' 0
system="$work/System Applications"
home="$work/Home With Spaces"
source="$work/source.noindex/CCLSH.app"
mkdir -p "$source/Contents" "$system" "$home/Applications"
cat > "$source/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>org.femtoemacs.cclsh</string>
</dict></plist>
PLIST
select_apps() { sh "$root/scripts/macos-app-location" "$system" "$home"; }
install_again() {
    apps=$(select_apps)
    mkdir -p "$apps"
    ditto "$source" "$apps/CCLSH.app"
    count=$(find "$system" "$home/Applications" -name CCLSH.app -type d | wc -l | tr -d ' ')
    test "$count" = 1 || { echo 'FAIL: installation created a second app' >&2; exit 1; }
}
# A new install goes to the system folder; repeats update that same app.
test "$(select_apps)" = "$system"
install_again
install_again
test "$(select_apps)" = "$system"
rm -rf "$system/CCLSH.app"
# An existing per-account installation must be updated, even with a system default.
ditto "$source" "$home/Applications/CCLSH.app"
install_again
install_again
test "$(select_apps)" = "$home/Applications"
test ! -e "$system/CCLSH.app"
# Explicit APPSDIR cannot create a second installed app either.
if sh "$root/scripts/macos-app-location" --check "$system" "" "$system" "$home" 2>/dev/null; then
    echo 'FAIL: an explicit second installation was accepted' >&2
    exit 1
fi
sh "$root/scripts/macos-app-location" --check "$home/Applications" "" "$system" "$home"
# Packaging to DESTDIR is staging, not a second installed application.
sh "$root/scripts/macos-app-location" --check "$system" "$work/stage" "$system" "$home"
# If both copies predate the fix, prefer the system copy (never the older user copy).
ditto "$source" "$system/CCLSH.app"
test "$(select_apps)" = "$system"
printf 'PASS: default Mac installs reuse the existing app across repeated cycles\n'
set_version() {
    /usr/libexec/PlistBuddy -c "Add :CFBundleShortVersionString string $2" "$1/Contents/Info.plist"
}
reconcile() { sh "$root/scripts/macos-app-location" --reconcile "$1" "" "$system" "$home"; }
# Missing and equal versions must never retire a copy.
reconcile "$system" 2> "$work/warning"
grep -q 'WARNING:' "$work/warning"
grep -q 'make uninstall-app' "$work/warning"
grep -Fq "$home/Applications/CCLSH.app" "$work/warning"
test -d "$home/Applications/CCLSH.app"
set_version "$system/CCLSH.app" 1.21
set_version "$home/Applications/CCLSH.app" 1.21
reconcile "$system"
test -d "$home/Applications/CCLSH.app"
# A newer user copy wins over an older system copy.
/usr/libexec/PlistBuddy -c 'Set :CFBundleShortVersionString 1.22' "$home/Applications/CCLSH.app/Contents/Info.plist"
test "$(select_apps)" = "$home/Applications"
reconcile "$system"
test -d "$home/Applications/CCLSH.app"
reconcile "$home/Applications"
test ! -e "$system/CCLSH.app"
test -f "$system/CCLSH-backups.noindex/"*/CCLSH.app/Contents/Info.plist
# Numeric comparison: 1.100 is newer than 1.22.
ditto "$source" "$system/CCLSH.app"
set_version "$system/CCLSH.app" 1.100
reconcile "$system"
test ! -e "$home/Applications/CCLSH.app"
reconcile "$system"
printf 'PASS: only strictly older releases are archived, in either location\n'
# Exercise the public removal target in a staging root, without a rebuild.
stage="$work/removal-stage"
mkdir -p "$stage/Applications" "$stage/untouched/CCLSH.app"
ditto "$source" "$stage/Applications/CCLSH.app"
make -C "$root" uninstall-app UNAME_S=Darwin DESTDIR="$stage" APPSDIR=/Applications
test ! -e "$stage/Applications/CCLSH.app"
test -d "$stage/untouched/CCLSH.app"
printf 'PASS: uninstall-app removes only the selected installed app\n'
# Privileged installation preserves the build user's Lean directory.
mkdir -p "$work/other-bin"
printf '#!/bin/sh\n' > "$work/other-bin/lean"
chmod +x "$work/other-bin/lean"
recorded_lean=$(cat "$root/build/lean-dir")
SUDO_USER=cclsh-test PATH="$work/other-bin:$PATH" \
    make -s -n -C "$root" build/lean-dir > "$work/sudo-build-plan"
grep -Fq "'$recorded_lean' > build/lean-dir.new" "$work/sudo-build-plan"
printf 'PASS: sudo install retains the existing Lean build setting\n'
