#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
build_dir=$(mktemp -d)
trap 'rm -rf "$build_dir"' EXIT
mkdir -p .build

if [[ $# -eq 0 ]]; then
    set -- PreferencesCheck LyricsCheck StatusCheck SystemMediaCheck InteractionCheck MotionCheck
elif [[ $# -eq 1 && "$1" == "--headless" ]]; then
    set -- PreferencesCheck LyricsCheck StatusCheck SystemMediaCheck
fi

target="$(uname -m)-apple-macosx14.0"
app_sources=()
for source in Sources/Boughmate/*.swift; do
    if [[ "$source" != Sources/Boughmate/Boughmate.swift ]]; then
        app_sources+=("$source")
    fi
done

for check in "$@"; do
    if [[ "$check" == SystemMediaCheck ]]; then
        xcrun clang -target "$target" -fobjc-arc -framework Foundation \
            Tests/SystemMediaCheck.m -o "$build_dir/Check"
    else
        swiftc -target "$target" -module-cache-path .build/module-cache -parse-as-library \
            "${app_sources[@]}" "Tests/$check.swift" -o "$build_dir/Check"
    fi
    "$build_dir/Check"
done
