#!/bin/bash
# Keep private credentials outside Actions. Store only the delta from the CI
# artifact to the signed APK and verify the round trip before committing it.
set -euo pipefail
dir=$(cd "$(dirname "$0")" && pwd)
run=${1:?Build run ID}
source_commit=${2:?Tested source commit}
unsigned=${3:?Unsigned release artifact}
signed=${4:?Signed release}
[[ $run =~ ^[0-9]+$ && $source_commit =~ ^[0-9a-f]{40}$ ]]
bash "$dir/../android/verify-apk.sh" "$signed"
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
cp "$unsigned" "$tmp/app.apk"
git -C "$tmp" init -q
git -C "$tmp" add app.apk
cp "$signed" "$tmp/app.apk"
git -C "$tmp" diff --binary -- app.apk > "$tmp/signature.patch"
test -s "$tmp/signature.patch"
test "$(wc -c < "$tmp/signature.patch")" -lt 1048576
git -C "$tmp" checkout -- app.apk
git -C "$tmp" apply --binary "$tmp/signature.patch"
cmp "$tmp/app.apk" "$signed"
cp "$tmp/signature.patch" "$dir/signature.patch"
printf '%s\n' "$run" "$source_commit" "$(sha256sum "$unsigned" | cut -d' ' -f1)" "$(sha256sum "$signed" | cut -d' ' -f1)" > "$dir/release.txt"
