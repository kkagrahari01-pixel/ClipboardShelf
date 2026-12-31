#!/bin/sh
set -eu

app="ClipboardShelf.app"
if [ -e "$app" ]; then rm -rf "$app"; fi
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
clang -fobjc-arc -framework Cocoa -framework Carbon Sources/ClipboardShelfObjC/main.m -o "$app/Contents/MacOS/ClipboardShelf"
cp Info.plist "$app/Contents/Info.plist"
codesign --force --deep --sign - "$app" >/dev/null
open "$app" || true
echo "Launched $app"
