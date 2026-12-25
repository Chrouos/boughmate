#!/bin/bash
set -euo pipefail

version_pattern='^([0-9]+\.[0-9]+\.[0-9]+)(-[0-9A-Za-z]+([.-][0-9A-Za-z]+)*)?$'
if [[ $# -ne 2 || ! "$1" =~ $version_pattern ]]; then
    echo "Usage: bash package-release.sh <version> <build-number>" >&2
    echo "Example: bash package-release.sh 0.1.0-preview.1 1" >&2
    exit 2
fi
version="$1"
short_version="${BASH_REMATCH[1]}"
build_number="$2"
if [[ ! "$build_number" =~ ^[1-9][0-9]{0,3}$ ]]; then
    echo "Build number must be an integer from 1 to 9999." >&2
    exit 2
fi

cd "$(dirname "$0")"
arch="$(uname -m)"
artifact_name="Boughmate-${version}-macOS-${arch}"
release_dir="$PWD/.build/releases"
mkdir -p "$release_dir"
staging_dir="$(mktemp -d "$release_dir/.staging.XXXXXXXX")"
trap 'rm -rf "$staging_dir"' EXIT

build_dir="$staging_dir/build"
BOUGHMATE_BUILD_DIR="$build_dir" BOUGHMATE_RELEASE_BUILD=1 bash run.sh --build-only

app="$staging_dir/Boughmate.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
mkdir -p "$app/Contents/Resources/docs"
cp LICENSE "$app/Contents/Resources/"
cp docs/open-source.md "$app/Contents/Resources/docs/"
cp -R "$build_dir/Pets" "$build_dir/Localization" "$app/Contents/Resources/"
cp "$build_dir/AppIcon.png" "$app/Contents/Resources/"
# codesign treats every file in MacOS as code, so only executables and libraries go there.
cp "$build_dir/Boughmate" "$build_dir/libBoughmateMedia.dylib" "$app/Contents/MacOS/"

iconset="$staging_dir/AppIcon.iconset"
mkdir -p "$iconset"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$build_dir/AppIcon.png" \
        --out "$iconset/icon_${size}x${size}.png" >/dev/null
    sips -z "$((size * 2))" "$((size * 2))" "$build_dir/AppIcon.png" \
        --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$iconset" -o "$app/Contents/Resources/AppIcon.icns"

cat > "$app/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>Boughmate</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon.icns</string>
    <key>CFBundleIdentifier</key>
    <string>io.github.chrouos.boughmate</string>
    <key>CFBundleName</key>
    <string>Boughmate</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$short_version</string>
    <key>CFBundleVersion</key>
    <string>$build_number</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSCalendarsFullAccessUsageDescription</key>
    <string>Boughmate shows your next event, the time left and its meeting link. Events are read on this Mac only.</string>
    <key>NSAppleEventsUsageDescription</key>
    <string>Boughmate finds the terminal tab your agent runs in, to go there when you click and to stay silent while you look at it. It never types into a terminal or reads what is in it.</string>
    <key>NSCameraUsageDescription</key>
    <string>Boughmate shows your camera in the notch as a mirror. Video stays on this Mac and is never recorded.</string>
</dict>
</plist>
EOF

plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app/Contents/MacOS/libBoughmateMedia.dylib"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
ditto -c -k --keepParent "$app" "$staging_dir/$artifact_name.zip"

output_dir="$(mktemp -d "$release_dir/$artifact_name.XXXXXXXX")"
mv "$app" "$staging_dir/$artifact_name.zip" "$output_dir/"
# The Homebrew cask offers the Apple Silicon ZIP. Commit it once the release is published.
if [[ "$arch" == arm64 ]]; then
    checksum="$(shasum -a 256 "$output_dir/$artifact_name.zip" | cut -d ' ' -f 1)"
    sed -i '' -e "s/^  version \".*\"/  version \"$version\"/" -e "s/^  sha256 \".*\"/  sha256 \"$checksum\"/" Casks/boughmate.rb
fi
printf 'App: %s\nZIP: %s\n' "$output_dir/Boughmate.app" "$output_dir/$artifact_name.zip"
