#!/bin/bash
set -eu
cd "$(dirname "$0")"
build=$(mktemp -d "${TMPDIR:-/tmp}/LatticeBuild.XXXXXX")
dest=${DEST_DIR:-"$PWD/.."}
app="$build/Lattice.app"
mkdir -p "$build" "$app/Contents/"{MacOS,Resources,Helpers} "$dest"
swift=(swiftc -O -whole-module-optimization -target arm64-apple-macosx14.0 -module-cache-path "${TMPDIR:-/tmp}/LatticeModules")
cp Resources/Info.plist "$app/Contents/"
(cd Firefox && zip -q -X "$build/Lattice-Firefox.zip" *.js *.svg *.html manifest.json)
cp "$build/Lattice-Firefox.zip" "$app/Contents/Resources/"
"${swift[@]}" Sources/{Theme,Mark}.swift Scripts/Icon.swift -o "$build/Icon"
"$build/Icon" "$app/Contents/Resources/Lattice.icns"
"${swift[@]}" Sources/{Paper,Journal,Bridge,Store}.swift Helper/main.swift -o "$app/Contents/Helpers/LatticeCapture"
"${swift[@]}" Sources/*.swift -o "$app/Contents/MacOS/Lattice"
codesign --force --sign - "$app/Contents/Helpers/LatticeCapture"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
ditto --noextattr "$app" "$dest/Lattice.app"
ditto -c -k --keepParent --norsrc "$app" "$dest/Lattice.zip"
cp "$build/Lattice-Firefox.zip" "$dest/"
echo "Built Lattice.app, Lattice.zip and Lattice-Firefox.zip"
