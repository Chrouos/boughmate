#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
build_dir=$(mktemp -d)
trap 'rm -rf "$build_dir"' EXIT
mkdir -p .build
cp -R Resources/Pets Resources/Localization "$build_dir/"

if [[ $# -eq 0 ]]; then
    set -- PreferencesCheck LocalizationCheck LyricsCheck StatusCheck CalendarCheck NotificationCheck FullScreenCheck CodexUsageCheck UpdateCheck SystemMediaCheck InteractionCheck MotionCheck
elif [[ $# -eq 1 && "$1" == "--headless" ]]; then
    set -- PreferencesCheck LocalizationCheck LyricsCheck StatusCheck CalendarCheck NotificationCheck FullScreenCheck CodexUsageCheck UpdateCheck SystemMediaCheck
fi

target="$(uname -m)-apple-macosx14.0"
app_sources=()
for source in Sources/Boughmate/*.swift; do
    if [[ "$source" != Sources/Boughmate/Boughmate.swift ]]; then
        app_sources+=("$source")
    fi
done

for check in "$@"; do
    executable="$build_dir/$check"
    if [[ "$check" == SystemMediaCheck ]]; then
        xcrun clang -target "$target" -fobjc-arc -framework Foundation \
            Tests/SystemMediaCheck.m -o "$executable"
    else
        swiftc -target "$target" -module-cache-path .build/module-cache -parse-as-library \
            "${app_sources[@]}" "Tests/$check.swift" -o "$executable"
    fi
    "$executable"
done
