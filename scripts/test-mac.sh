#!/bin/sh
# Runs the Blood tests, then the checks for the macOS native code.
set -eu
cd "$(dirname "$0")/.."
"${BLOOD:-blood}" test
mkdir -p build
clang -fobjc-arc -Wall -Wextra native/mac_test.m -o build/mac_test \
    -framework AppKit -framework ImageIO -framework CoreGraphics -framework CoreText -framework UniformTypeIdentifiers
build/mac_test
