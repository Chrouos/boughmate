#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
build_dir="${BOUGHMATE_BUILD_DIR:-.build}"
mkdir -p "$build_dir"
target="$(uname -m)-apple-macosx14.0"
# Report every file's errors, not only those of the first batch that fails.
swift_flags=(-parse-as-library -continue-building-after-errors)
if [[ "${BOUGHMATE_RELEASE_BUILD:-0}" == 1 ]]; then
    swift_flags+=(-O)
fi
xcrun clang -target "$target" -dynamiclib -fobjc-arc -framework Foundation \
    Sources/SystemMedia/SystemMedia.m -o "$build_dir/libBoughmateMedia.dylib"
build_revision=""
if [[ -e .git ]]; then
    build_revision="$(git rev-parse --verify HEAD 2>/dev/null || true)"
fi
revision_literal=nil
if [[ "$build_revision" =~ ^[0-9a-f]{40}$ ]]; then
    revision_literal="\"$build_revision\""
fi
printf 'enum BuildRevision { static let current: String? = %s }\n' "$revision_literal" > "$build_dir/BuildRevision.swift"
# A source build has no app bundle, so the privacy prompt reads this embedded Info.plist instead.
# Its identifier also names the preferences domain; verification builds pass their own to keep yours untouched.
bundle_id="${BOUGHMATE_BUNDLE_ID:-io.github.chrouos.boughmate.source}"
cat > "$build_dir/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key>
    <string>$bundle_id</string>
    <key>CFBundleName</key>
    <string>Boughmate</string>
    <key>NSCalendarsFullAccessUsageDescription</key>
    <string>Boughmate shows your next event, the time left and its meeting link. Events are read on this Mac only.</string>
    <key>NSAppleEventsUsageDescription</key>
    <string>Boughmate finds the terminal tab your agent runs in, to go there when you click and to stay silent while you look at it. It never types into a terminal or reads what is in it.</string>
    <key>NSCameraUsageDescription</key>
    <string>Boughmate shows your camera in the notch as a mirror. Video stays on this Mac and is never recorded.</string>
</dict>
</plist>
EOF
swiftc -target "$target" -module-cache-path "$build_dir/module-cache" \
    "${swift_flags[@]}" Sources/Boughmate/*.swift \
    "$build_dir/BuildRevision.swift" -o "$build_dir/Boughmate" \
    -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker "$build_dir/Info.plist"
cp Resources/AppIcon-transparent.png "$build_dir/AppIcon.png"
mkdir -p "$build_dir/Pets"
rsync -a --delete Resources/Pets/ "$build_dir/Pets/"
mkdir -p "$build_dir/Localization"
rsync -a --delete Resources/Localization/ "$build_dir/Localization/"
if [[ "${1:-}" == "--build-only" ]]; then
    exit 0
fi
exec "$build_dir/Boughmate"
