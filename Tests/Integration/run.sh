#!/bin/bash
set -eu
cd "$(dirname "$0")/../.."
work=$(mktemp -d "/private/tmp/Lattice-Test.XXXXXX")
echo "Snapshots and temporary library in $work"
export LATTICE_TEST_HOME="$work"
swift=(swiftc -O -D TESTING -module-cache-path /private/tmp/LatticeModules)
"${swift[@]}" Sources/{Paper,Journal,Store,Bridge}.swift Helper/main.swift -o "$work/Host"
"${swift[@]}" Sources/*.swift Tests/Integration/*.swift -o "$work/UI"
"$work/UI"
export LATTICE_TEST_HOME="$work/measure"
"$work/UI" measure
"$work/UI" 5000
"$work/UI" measure
