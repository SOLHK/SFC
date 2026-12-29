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
capture empty 12
data=$(xcrun simctl get_app_container "$device" "$id" data)
mkdir -p "$data/Library/Application Support"
cp "$RUNNER_TEMP/Ledger.json" "$data/Library/Application Support/"
capture home 6
capture order 12
capture expense 12
capture stats 9
capture cloud 9
capture history 9
xcrun simctl ui "$device" appearance dark
capture dark 5
