#!/bin/bash
# Only run on the ephemeral Android 17 test emulator.
set -euo pipefail
[[ ${ANDROID_SERIAL:-} == emulator-5554 ]]
[[ $(adb shell getprop ro.kernel.qemu | tr -d '\r') == 1 || $(adb shell getprop ro.boot.qemu | tr -d '\r') == 1 ]]
stable=dev.jimlewis.trackmeat.stable
old=dev.jimlewis.trackmeat
entry="$stable/$old.LauncherActivity"
wait_for_app() {
    local component="$1"
    for i in {1..40}; do
        if adb shell dumpsys activity activities | grep -E 'topResumedActivity|mResumedActivity|ResumedActivity:' | grep -F -e "$component" -e "${component/\/./\/$old.}" >/dev/null; then
            echo "Foreground activity verified: $component"
            return
        fi
        sleep 1
    done
    adb shell dumpsys activity activities | grep 'ResumedActivity' || true
    adb logcat -d -b crash -t 100
    exit 1
}
open_icon() {
    adb shell am start -W -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -n "$entry"
}
adb install "$1"
open_icon
wait_for_app "$stable/$old.MainActivity"
adb shell am force-stop "$stable"
adb shell pm clear "$stable"
if [[ -f fixture/track-meat.apk ]]; then
    # On subsequent releases exercise a real in-place upgrade as well.
    adb uninstall "$stable"
    adb install fixture/track-meat.apk
    open_icon
    wait_for_app "$stable/$old.MainActivity"
    adb install -r "$1"
    open_icon
    wait_for_app "$stable/$old.MainActivity"
    adb shell am force-stop "$stable"
    adb shell pm clear "$stable"
fi
adb install "$2"
# Put a sample workbook in the disposable debug preview's own storage.
adb shell run-as "$old" mkdir -p files
adb shell -T run-as "$old" tee files/retained.ods < examples/demo.ods > /dev/null
preview_unchanged() {
    adb exec-out run-as "$old" cat files/retained.ods | cmp - examples/demo.ods
    echo "Preview workbook intact"
}
preview_unchanged
open_icon
wait_for_app "$old/.MainActivity"
adb shell am force-stop "$old"
adb install -r "$1"
open_icon
wait_for_app "$old/.MainActivity"
preview_unchanged
adb shell am start -W -a "$stable.CHOOSE" -n "$entry"
wait_for_app "$entry"
adb shell uiautomator dump /sdcard/choice.xml
adb pull /sdcard/choice.xml "$RUNNER_TEMP/choice.xml"
read -r x y < <(python3 - "$RUNNER_TEMP/choice.xml" <<'PY'
import re, sys, xml.etree.ElementTree as ET
dialog = ET.parse(sys.argv[1])
for button in dialog.iter("node"):
    if button.get("text", "").lower() == "new app":
        a,b,c,d = map(int,re.findall(r"\d+",button.get("bounds")))
        print((a+c)//2,(b+d)//2)
        break
else:
    raise SystemExit("Could not find the new-app option")
PY
)
adb shell input tap "$x" "$y"
wait_for_app "$stable/$old.MainActivity"
adb shell am force-stop "$stable"
open_icon
wait_for_app "$stable/$old.MainActivity"
preview_unchanged
