#!/bin/bash
# Every update must be installable over the last published stable Android build.
set -euo pipefail
candidate=${1:?Signed APK}
: "${GITHUB_REPOSITORY:?Missing repository}"
: "${ANDROID_BUILD_TOOLS:?Missing build tools}"
code() {
    local value
    value=$("$ANDROID_BUILD_TOOLS/aapt2" dump badging "$1" | sed -n "s/^package: .*versionCode='\([0-9]*\)'.*/\1/p")
    [[ $value =~ ^[1-9][0-9]*$ ]] || exit 1
    echo "$value"
}
current=$(code "$candidate")
previous=$(gh api --paginate "repos/$GITHUB_REPOSITORY/releases?per_page=100" --jq '
    .[] | select(.draft == false and .prerelease == false)
    | select(.tag_name | test("^android-[0-9]+[.][0-9]+[.][0-9]+$"))
    | select(any(.assets[]; .name == "track-meat.apk")) | .tag_name' | sed -n '1p')
if [[ -z $previous ]]; then
    [[ $current == 8 ]] || { echo "Missing previous signed Track Meat release" >&2; exit 1; }
    echo "First stable Track Meat release"
    exit 0
fi
gh release download "$previous" -p track-meat.apk -D fixture
bash android/verify-apk.sh fixture/track-meat.apk
last=$(code fixture/track-meat.apk)
(( current > last )) || { echo "Increase versionCode above $last before publishing." >&2; exit 1; }
echo "Checking upgrade from $previous ($last) to version code $current"
