#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
log="$PWD/Glimpse-build.log"
exec > >(tee "$log") 2>&1
trap 'echo "Build stopped at line $LINENO. See $log"' ERR
if [[ $(uname -s) != Darwin ]]; then
    echo "Run this on a Mac."
    exit 1
fi
if ! xcode-select -p >/dev/null 2>&1; then
    echo "Install Apple's Command Line Tools, then run this again."
    xcode-select --install
    exit 1
fi
sw_vers
xcrun --sdk macosx swiftc --version
plutil -lint Info.plist
stage=$(mktemp -d "$PWD/.build.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
echo "Compiling Glimpse…"
xcrun --sdk macosx swiftc -swift-version 5 -parse-as-library -target "$(uname -m)-apple-macosx14.0" -import-objc-header Archive.h -larchive main.swift Archive.swift Formats.swift Tabs.swift PaneLayout.swift -o "$stage/Glimpse"
test -x "$stage/Glimpse"
app="$stage/Glimpse.app"
contents="$app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
mv "$stage/Glimpse" "$contents/MacOS/"
cp -X Info.plist "$contents/"
cp -X Glimpse.icns Preview.png Welcome.html archive.py "$contents/Resources/"
mkdir -p "$contents/Resources/Sounds"
cp -X Sounds/*.wav "$contents/Resources/Sounds/"
mkdir -p "$contents/Resources/Inspector"
cp -X Inspector/index.html Inspector/viewer.js Inspector/Notices.txt "$contents/Resources/Inspector/"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
dest="$PWD/Glimpse.app"
if [[ -e "$dest" || -L "$dest" ]]; then
    dest="$PWD/Glimpse-$(date +%Y%m%d-%H%M%S)-$$.app"
fi
mv "$app" "$dest"
echo "Built and verified $dest"
trap - ERR
open -R "$dest"
open "$dest"
