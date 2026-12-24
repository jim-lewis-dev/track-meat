#!/bin/bash
# Only use the signed release workflow's empty, disposable Android 17 emulator.
set -euo pipefail
[[ ${GITHUB_ACTIONS:-} == true && ${ANDROID_SERIAL:-} == emulator-5554 ]]
# Bound every device operation, including installation and a stalled package manager.
run_adb() { timeout -k 5s 75s adb "$@"; }
[[ $(run_adb shell getprop ro.kernel.qemu | tr -d '\r') == 1 || $(run_adb shell getprop ro.boot.qemu | tr -d '\r') == 1 ]]
[[ $(run_adb shell getprop ro.build.version.sdk | tr -d '\r') == 37 ]]
stable=dev.jimlewis.trackmeat.stable
old=dev.jimlewis.trackmeat
main="$stable/$old.MainActivity"
candidate=${1:?Signed APK}
preview=${2:?Preview APK}
previous=fixture/track-meat.apk
[[ -s $candidate && -s $preview && -s $previous && -s examples/demo.ods ]]
packages=$(run_adb shell pm list packages | tr -d '\r')
[[ -n $packages ]]
if grep -Fx -e "package:$stable" -e "package:$old" <<< "$packages"; then
    echo "Expected an empty test emulator" >&2
    exit 1
fi

intent=(-a android.intent.action.MAIN -c android.intent.category.LAUNCHER -p "$stable")
open_app() {
    # Let Android resolve each version's real launcher, including 2.4.13.
    local resolved
    resolved=$(run_adb shell cmd package resolve-activity --brief "${intent[@]}" | tr -d '\r' | tail -n 1)
    echo "Resolved launcher: $resolved"
    [[ $resolved == "$main" || ( ${1:-} == previous && $resolved == "$stable/$old.LauncherActivity" ) ]]
    # Android's home screen launches the resolved component explicitly. A
    # package-only intent can be filtered after force-stop without DEFAULT.
    run_adb shell am force-stop "$stable"
    run_adb shell am start -W -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -n "$resolved"
    for i in {1..40}; do
        if run_adb shell dumpsys activity activities | grep -E 'topResumedActivity|mResumedActivity|ResumedActivity:' | grep -F "$main" >/dev/null; then
            echo "Foreground activity verified: $main"
            return
        fi
        sleep 1
    done
    run_adb shell dumpsys activity activities | grep 'ResumedActivity' || true
    run_adb logcat -d -b crash -t 100
    exit 1
}
preview_unchanged() {
    run_adb exec-out run-as "$old" cat files/retained.ods | cmp - examples/demo.ods
    echo "Preview workbook intact"
}

# Check the real signed UI. The previous release selects its own demo ODS,
# so a clean reinstall or forgotten workbook selection will fail the test.
screen() {
    python3 - "$@" <<'PYUI'
import re, subprocess, sys, time, xml.etree.ElementTree as ET

def adb(*args):
    return subprocess.check_output(["adb", *args], timeout=20)

kind, pattern = sys.argv[1:]
labels = set()
for _ in range(9):
    try:
        adb("shell", "uiautomator", "dump", "/sdcard/track-screen.xml")
        tree = ET.fromstring(adb("exec-out", "cat", "/sdcard/track-screen.xml"))
    except (subprocess.SubprocessError, ET.ParseError):
        time.sleep(1)
        continue
    labels.clear()
    for node in tree.iter("node"):
        if node.get("package") != "dev.jimlewis.trackmeat.stable":
            continue
        values = [node.get(attr, "").strip() for attr in ("text", "content-desc")]
        labels.update(v for v in values if v)
        if not any(re.fullmatch(pattern, v, re.I) for v in values):
            continue
        if kind == "tap":
            x1, y1, x2, y2 = map(int, re.findall(r"-?\d+", node.get("bounds")))
            if x2 <= x1 or y2 <= y1:
                continue
            adb("shell", "input", "tap", str((x1+x2)//2), str((y1+y2)//2))
        print("Verified screen control", pattern, kind)
        sys.exit(0)
    time.sleep(1)
raise SystemExit(f"Missing {pattern!r} in test app. Found {sorted(labels)[:25]}")
PYUI
}

echo "Clean install"
run_adb install "$candidate"
open_app candidate
screen expect "Open workbook"
run_adb uninstall "$stable"

echo "Upgrade the previous signed release in place"
run_adb install "$previous"
open_app previous
screen tap "Workbook( and settings| *[▾▼])?"
screen tap "Open demo"
screen expect "demo[.]ods"
run_adb install -r "$candidate"
open_app candidate
screen expect "demo[.]ods"
echo "Signed upgrade retained the chosen workbook"
run_adb uninstall "$stable"

echo "Install beside the original preview and open the new app directly"
run_adb install "$preview"
run_adb shell run-as "$old" mkdir -p files
run_adb shell -T run-as "$old" tee files/retained.ods < examples/demo.ods > /dev/null
preview_unchanged
run_adb install "$candidate"
open_app candidate
screen expect "Open workbook"
preview_unchanged
