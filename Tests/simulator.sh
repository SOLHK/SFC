set -euo pipefail
device="$DEVICE"
xcrun simctl install "$device" build/Build/Products/Debug-iphonesimulator/SFC.app
id=com.solhk.sfc
mkdir screenshots
capture() {
  xcrun simctl launch --terminate-running-process "$device" "$id" -AppleLanguages '(zh-Hans)' -AppleLocale zh_CN "$1"
  sleep "$2"
  xcrun simctl io "$device" screenshot "screenshots/$1.png"
  xcrun simctl terminate "$device" "$id"
}
if [[ "$FOCUS" != true ]]; then capture empty 25; fi
data=$(xcrun simctl get_app_container "$device" "$id" data)
mkdir -p "$data/Library/Application Support"
cp "$RUNNER_TEMP/Ledger.json" "$data/Library/Application Support/"
capture order 60
capture stats 45
if [[ "$FOCUS" = true ]]; then exit 0; fi
capture home 25
capture expense 30
capture cloud 30
capture history 30
xcrun simctl ui "$device" appearance dark
capture dark 25
