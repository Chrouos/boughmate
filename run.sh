#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
mkdir -p .build
target="$(uname -m)-apple-macosx14.0"
swiftc -target "$target" -module-cache-path .build/module-cache \
    -parse-as-library Sources/Boughmate/Boughmate.swift -o .build/Boughmate
exec .build/Boughmate
