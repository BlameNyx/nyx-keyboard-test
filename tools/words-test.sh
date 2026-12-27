#!/bin/bash
# Tries the correcting without a phone, on a Mac or on Linux with Swift.
set -euo pipefail
cd "$(dirname "$0")/.."
out=$(mktemp -d); trap 'rm -rf "$out"' EXIT
swiftc -O -o "$out/test" tools/words-test/main.swift Keyboard/Lexicon.swift Keyboard/Speller.swift
"$out/test" "$PWD"
