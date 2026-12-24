#!/bin/bash
# Verify artifacts before distribution. Signing credentials are never needed here.
set -euo pipefail
cd_root=$(cd "$(dirname "$0")" && pwd)
apk=${1:?Supply the signed Track Meat APK}
: "${ANDROID_BUILD_TOOLS:?Set ANDROID_BUILD_TOOLS to the SDK build-tools directory}"
expected=$(cat "$cd_root/certificate.sha256")
[[ $expected =~ ^[0-9a-f]{64}$ ]] || exit 1
report=$("$ANDROID_BUILD_TOOLS/apksigner" verify --verbose --print-certs "$apk")
grep -Fxq "Number of signers: 1" <<< "$report"
if ! grep -Fxq "Signer #1 certificate SHA-256 digest: $expected" <<< "$report"; then
    echo 'Signing certificate mismatch. Do not distribute this APK.' >&2
    exit 1
fi
"$ANDROID_BUILD_TOOLS/zipalign" -c -P 16 4 "$apk"
badging=$("$ANDROID_BUILD_TOOLS/aapt2" dump badging "$apk")
grep -q "^package: name='dev.jimlewis.trackmeat.stable' " <<< "$badging"
if [[ ${2:-} == --installed && $(sha256sum "$apk" | cut -d' ' -f1) == ecefc5060de37ec66de021d4f46af6911f1cd9dd3debbbdc8679973b877e4bf6 ]]; then
    # Only the exact published 2.4.13 APK used a different entry point.
    echo "Verified 2.4.13 upgrade fixture"
else
    grep -Fq "launchable-activity: name='dev.jimlewis.trackmeat.MainActivity'" <<< "$badging"
fi
if grep -q "^application-debuggable" <<< "$badging"; then
    echo 'Debug build rejected.' >&2
    exit 1
fi
echo "Track Meat release verified with certificate $expected"
