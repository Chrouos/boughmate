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
swiftc -target "$target" -module-cache-path "$build_dir/module-cache" \
    "${swift_flags[@]}" Sources/Boughmate/*.swift \
    "$build_dir/BuildRevision.swift" -o "$build_dir/Boughmate"
cp Resources/AppIcon-transparent.png "$build_dir/AppIcon.png"
mkdir -p "$build_dir/Pets"
rsync -a --delete Resources/Pets/ "$build_dir/Pets/"
mkdir -p "$build_dir/Localization"
rsync -a --delete Resources/Localization/ "$build_dir/Localization/"
if [[ "${1:-}" == "--build-only" ]]; then
    exit 0
fi
exec "$build_dir/Boughmate"
