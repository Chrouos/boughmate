#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
mkdir -p .build
target="$(uname -m)-apple-macosx14.0"
xcrun clang -target "$target" -dynamiclib -fobjc-arc -framework Foundation \
    Sources/SystemMedia/SystemMedia.m -o .build/libBoughmateMedia.dylib
swiftc -target "$target" -module-cache-path .build/module-cache \
    -parse-as-library Sources/Boughmate/*.swift -o .build/Boughmate
cp Resources/AppIcon-transparent.png .build/AppIcon.png
if [[ "${1:-}" == "--build-only" ]]; then
    exit 0
fi
exec .build/Boughmate
