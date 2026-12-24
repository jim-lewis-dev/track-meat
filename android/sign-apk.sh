#!/bin/bash
# Sign on the build owner's machine. Secrets never enter the project tree or logs.
set -euo pipefail
umask 077
root=$(cd "$(dirname "$0")" && pwd)
input=${1:?Supply the unsigned release APK}
keydir=${2:?Supply the directory of the private signing backup}
output=${3:?Supply a new APK output path}
: "${ANDROID_BUILD_TOOLS:?Set ANDROID_BUILD_TOOLS to the SDK build-tools directory}"
[[ -s "$input" && ! -e "$output" && ! -L "$output" ]] || exit 1
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
"$ANDROID_BUILD_TOOLS/zipalign" -P 16 -f 4 "$input" "$tmp/aligned.apk"
"$ANDROID_BUILD_TOOLS/apksigner" sign --ks "$keydir/track-meat.p12" --ks-key-alias track-meat \
    --ks-pass "file:$keydir/store-pass" --key-pass "file:$keydir/store-pass" \
    --v1-signing-enabled false --v2-signing-enabled true --v3-signing-enabled true \
    --v4-signing-enabled false --out "$tmp/signed.apk" "$tmp/aligned.apk"
bash "$root/verify-apk.sh" "$tmp/signed.apk"
cp -n "$tmp/signed.apk" "$output"
cmp "$tmp/signed.apk" "$output"
sha256sum "$output"
