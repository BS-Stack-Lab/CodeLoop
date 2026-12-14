#!/bin/bash
set -eu
cd "$(dirname "$0")"
app=build/CodeLoop.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
plutil -lint Info.plist
cp Info.plist "$app/Contents/"
swift -module-cache-path build/cache Icon.swift
cp build/CodeLoop.icns "$app/Contents/Resources/CodeLoop.icns"
swiftc -O -target arm64-apple-macos14.0 -module-cache-path build/cache -warnings-as-errors Sources/*.swift -o "$app/Contents/MacOS/CodeLoop"
codesign --force --sign - "$app"
codesign --verify --strict --verbose=2 "$app"
