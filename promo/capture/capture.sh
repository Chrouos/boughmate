#!/bin/bash
# Films the app's views for the videos: capture.sh <zh|en> <output folder> [clip,clip…]
# Works on a copy of the sources in which a few read-only properties can be set.
set -euo pipefail
cd "$(dirname "$0")/../.."
build="${BOUGHMATE_CAPTURE_BUILD:-$(mktemp -d)}"
mkdir -p "$build/src"
if [[ ! -x "$build/Capture" || promo/capture/Capture.swift -nt "$build/Capture" ]]; then
    rm -f "$build"/src/*
    cp Sources/Boughmate/*.swift "$build/src/"
    rm "$build/src/Boughmate.swift"
    cp -R Resources/Pets Resources/Localization "$build/"
    f="$build/src/NotchController.swift"
    sed -i '' -E \
        -e 's/private\(set\) var (cameraInset|cameraWidth|collapsedWidth|shapeSize|compactStatusMetrics)/var \1/' \
        -e 's/private var isCompactTrackPlaying/var isCompactTrackPlaying/' \
        -e 's/let lyrics = LyricsPlayback\(\)/let lyrics = LyricsPlayback(fetchLyrics: { _ in captureLyrics })/' "$f"
    echo 'nonisolated(unsafe) var captureLyrics: TimedLyrics?' >> "$f"
    target="$(uname -m)-apple-macosx14.0"
    swiftc -target "$target" -module-cache-path .build/module-cache -parse-as-library -O -j 8 \
        "$build"/src/*.swift promo/capture/Capture.swift -o "$build/Capture"
fi
"$build/Capture" "$@"
