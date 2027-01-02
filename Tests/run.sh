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
               -o -name 'Boughmate.preview.*.plist' -o -name 'Boughmate.screenshots.*.plist' \
               -o -name 'MenuBarLiveCheck.plist' \) \
            -newer "$marker" -delete 2>/dev/null || true
    }
    sweep
    (sleep 10; sweep; rm -f "$marker") </dev/null >/dev/null 2>&1 &
}
trap remove_check_preferences EXIT
mkdir -p .build
cp -R Resources/Pets Resources/Localization "$build_dir/"

if [[ $# -eq 0 ]]; then
    set -- PreferencesCheck LocalizationCheck DocsCheck LyricsCheck StatusCheck FanCheck CalendarCheck NotificationCheck TerminalTabCheck QuestCheck ApprovalCheck FullScreenCheck ShelfCheck MirrorCheck DevServersCheck MenuBarCheck CodexUsageCheck UpdateCheck SystemMediaCheck InteractionCheck MotionCheck HomeDragCheck
elif [[ $# -eq 1 && "$1" == "--headless" ]]; then
    set -- PreferencesCheck LocalizationCheck DocsCheck LyricsCheck StatusCheck FanCheck CalendarCheck NotificationCheck TerminalTabCheck QuestCheck ApprovalCheck FullScreenCheck ShelfCheck MirrorCheck DevServersCheck MenuBarCheck CodexUsageCheck UpdateCheck SystemMediaCheck
fi

target="$(uname -m)-apple-macosx14.0"
app_sources=()
for source in Sources/Boughmate/*.swift; do
    if [[ "$source" != Sources/Boughmate/Boughmate.swift ]]; then
        app_sources+=("$source")
    fi
done
swift_checks=()
for check in "$@"; do
    if [[ "$check" != SystemMediaCheck ]]; then
        swift_checks+=("$check")
    fi
done

# The app is compiled once, as a library that every check links, instead of again for each check.
if [[ ${#swift_checks[@]} -gt 0 ]]; then
    swiftc -target "$target" -module-cache-path .build/module-cache -parse-as-library \
        -j "$(sysctl -n hw.ncpu)" -enable-testing -module-name BoughmateApp \
        -emit-module -emit-module-path "$build_dir/BoughmateApp.swiftmodule" \
        -emit-library -static -o "$build_dir/libBoughmateApp.a" "${app_sources[@]}"
fi

# Checks import the app from a copy; #sourceLocation keeps errors pointing at the file in Tests.
compile_check() {
    local copy="$build_dir/$1+App.swift"
    {
        echo '@testable import BoughmateApp'
        echo "#sourceLocation(file: \"Tests/$1.swift\", line: 1)"
        cat "Tests/$1.swift"
    } > "$copy"
    swiftc -target "$target" -module-cache-path .build/module-cache -parse-as-library \
        -I "$build_dir" -L "$build_dir" -lBoughmateApp "$copy" -o "$build_dir/$1"
}
export -f compile_check
export build_dir target
if [[ ${#swift_checks[@]} -gt 0 ]]; then
    printf '%s\n' "${swift_checks[@]}" | xargs -P 4 -I{} bash -c 'set -euo pipefail; compile_check "$1"' _ {}
fi

# Checks run one at a time: they share the screen, the notification centre and the preferences folder.
for check in "$@"; do
    if [[ "$check" == SystemMediaCheck ]]; then
        xcrun clang -target "$target" -fobjc-arc -framework Foundation \
            Tests/SystemMediaCheck.m -o "$build_dir/$check"
    fi
    "$build_dir/$check"
done
