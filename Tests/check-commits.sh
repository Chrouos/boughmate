#!/bin/bash
# Checks the commits in a range: bash Tests/check-commits.sh origin/main..HEAD
#   - The subject starts with one Gitmoji and a space, then an imperative English summary.
#   - A guide that exists in both languages changes in both within the same commit.
set -euo pipefail

cd "$(dirname "$0")/.."
if [[ $# -ne 1 ]]; then
    echo "Usage: bash Tests/check-commits.sh <range>" >&2
    exit 2
fi

# For several kinds of change in one commit, the one that says why it was made.
gitmoji='✨ new feature
🐛 bug fix
💄 UI and styling
💫 animations and transitions
🚸 easier to use
♿️ accessibility
♻️ refactoring
🎨 code structure
⚡️ performance
🔥 removing code or files
✅ tests
📝 documentation
✏️ typos and wording
💬 interface text
🍱 images, icons and other assets
🔨 development or build scripts
🔧 configuration and file settings
👷 CI
🔖 release or version'
# Some keyboards leave out the invisible emoji variation selector, so it is ignored.
selector=$'\xef\xb8\x8f'
known="${gitmoji//$selector/}"

commits=$(git rev-list --no-merges --reverse "$1")
count=0
failed=0
fail() {
    echo "FAIL ${commit:0:7} \"$subject\": $1"
    failed=1
}
for commit in $commits; do
    count=$((count + 1))
    subject=$(git log -1 --format=%s "$commit")
    plain="${subject//$selector/}"
    emoji="${plain%% *}"
    if [[ "$plain" != *" "* ]] || ! grep -qF -- "$emoji " <<<"$(sed -E 's/^([^ ]+ ).*/\1/' <<<"$known")"; then
        fail "start the subject with one of the Gitmoji below and a space"
    elif [[ ! "${plain#* }" =~ ^[A-Za-z] ]]; then
        fail "write the summary in English, starting with a verb"
    fi

    changed=$(git -c core.quotePath=false diff-tree --root --no-commit-id --name-only -r "$commit")
    for english in $(git ls-tree --name-only "$commit" docs/module/en/); do
        chinese="docs/module/${english##*/}"
        if grep -qxF "$english" <<<"$changed" && ! grep -qxF "$chinese" <<<"$changed"; then
            fail "$english changed, so change $chinese in the same commit"
        elif grep -qxF "$chinese" <<<"$changed" && ! grep -qxF "$english" <<<"$changed"; then
            fail "$chinese changed, so change $english in the same commit"
        fi
    done
done
if [[ $failed -ne 0 ]]; then
    printf '\nGitmoji:\n%s\n' "$gitmoji"
    exit 1
fi
echo "Commit checks passed: $count commits"
