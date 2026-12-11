#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
build_dir=$(mktemp -d)
touch "$build_dir/started"
# Each check keeps its preferences in a throwaway suite. Emptying a suite still leaves its file
# behind, and a failed check exits before emptying it, so remove the files this run wrote.
remove_check_preferences() {
    find "$HOME/Library/Preferences" -maxdepth 1 -type f \
        \( -name 'Boughmate.check.*.plist' -o -name 'Boughmate.pages.*.plist' \
           -o -name 'Boughmate.preview.*.plist' -o -name 'Boughmate.screenshots.*.plist' \) \
        -newer "$build_dir/started" -delete 2>/dev/null || true
    rm -rf "$build_dir"
}
trap remove_check_preferences EXIT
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
