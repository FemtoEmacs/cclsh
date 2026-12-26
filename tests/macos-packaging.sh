#!/bin/sh
# Regressions from Antonio Luiz's Intel report: PNG dimensions, direct
# ICNS encoding, and signing a bundle carrying Finder/resource metadata.
set -eu
app=$1
work=$(mktemp -d /tmp/cclsh-mac-package.XXXXXX)
trap 'rm -rf "$work"' 0
swift -module-cache-path build/swift-cache tests/macos-icon.swift "$app/Contents/Resources/CCLSH.icns"
ditto "$app" "$work/CCLSH.app"
xattr -wx com.apple.FinderInfo 0000000000000000000000000000000000000000000000000000000000000001 "$work/CCLSH.app"
xattr -w com.apple.ResourceFork test "$work/CCLSH.app/Contents/Resources/CCLSH.icns"
sh scripts/sign-macos-app "$work/CCLSH.app"
if xattr -lr "$work/CCLSH.app" | grep -E 'com.apple.(FinderInfo|ResourceFork)' >/dev/null; then
    echo 'FAIL: signing metadata was retained' >&2
    exit 1
fi
printf 'PASS Mac packaging: direct ICNS, exact pixels, signing with Finder metadata\n'
