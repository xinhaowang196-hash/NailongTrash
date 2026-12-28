#!/bin/bash
set -euo pipefail
project="$(cd "$(dirname "$0")/.." && pwd)"
root="$project"
work="$root/.build"
smoke="$work/Check.app/Contents"
mkdir -p "$smoke"/{MacOS,Resources}
cp "$project/Info.plist" "$smoke/Info.plist"
plutil -replace CFBundleIdentifier -string io.github.nailongtrash.DragonTrash.Check "$smoke/Info.plist"
cp -R "$root/Assets/" "$smoke/Resources/"
swiftc -D TESTING -module-cache-path "$work/cache" "$project"/Sources/{DragonApp,FileDrop,Scene,Placement,Views}.swift "$project/Tests/Smoke.swift" -o "$smoke/MacOS/DragonTrash"
"$smoke/MacOS/DragonTrash" "$@"
