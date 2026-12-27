#!/bin/bash
# Tries swipe typing without a phone, on a Mac or on Linux with Swift.
set -euo pipefail
cd "$(dirname "$0")/.."
out=$(mktemp -d); trap 'rm -rf "$out"' EXIT
swiftc -O -o "$out/test" tools/swipe-test/main.swift Keyboard/Lexicon.swift Keyboard/Swiper.swift
"$out/test" "$PWD" "$@"
