#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d /private/tmp/Lattice-Unit.XXXXXX)
for module in Store BibTeX Journal MathText AuthorNames TitleText PublicationLookup; do
    deps=()
    case $module in
        Store) deps=(Sources/Paper.swift Sources/Journal.swift) ;;
        BibTeX|PublicationLookup) deps=(Sources/Paper.swift Sources/AuthorNames.swift) ;;
    esac
    swiftc -module-cache-path /private/tmp/LatticeModules ${deps[@]+"${deps[@]}"} "Sources/$module.swift" "Tests/$module/main.swift" -o "$work/$module"
    "$work/$module"
done
node --test Tests/Firefox/*.test.js
Tests/Integration/run.sh
