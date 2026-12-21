#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
build_dir=$(mktemp -d)
touch "$build_dir/started"
# Each check keeps its preferences in a throwaway suite. Emptying a suite still leaves its file
# behind, and a failed check exits before emptying it, so remove the files this run wrote.
# cfprefsd writes an emptied suite's file a few seconds after its check exits, so the files are
# removed again once that has happened, in the background so the run does not wait for it.
remove_check_preferences() {
    local marker
    marker=$(mktemp)
    touch -r "$build_dir/started" "$marker"
    rm -rf "$build_dir"
    sweep() {
        find "$HOME/Library/Preferences" -maxdepth 1 -type f \
            \( -name 'Boughmate.check.*.plist' -o -name 'Boughmate.pages.*.plist' \
               -o -name 'Boughmate.preview.*.plist' -o -name 'Boughmate.screenshots.*.plist' \) \
            -newer "$marker" -delete 2>/dev/null || true
    }
    sweep
    (sleep 10; sweep; rm -f "$marker") </dev/null >/dev/null 2>&1 &
}
trap remove_check_preferences EXIT
mkdir -p .build
cp -R Resources/Pets Resources/Localization "$build_dir/"

if [[ $# -eq 0 ]]; then
    set -- PreferencesCheck LocalizationCheck LyricsCheck StatusCheck FanCheck CalendarCheck NotificationCheck ApprovalCheck FullScreenCheck ShelfCheck MirrorCheck CodexUsageCheck UpdateCheck SystemMediaCheck InteractionCheck MotionCheck
elif [[ $# -eq 1 && "$1" == "--headless" ]]; then
    set -- PreferencesCheck LocalizationCheck LyricsCheck StatusCheck FanCheck CalendarCheck NotificationCheck ApprovalCheck FullScreenCheck ShelfCheck MirrorCheck CodexUsageCheck UpdateCheck SystemMediaCheck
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
