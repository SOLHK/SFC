set -euo pipefail
device=$(xcrun simctl list devices available -j | python3 -c '
import json,sys
phones = [p for k,ps in json.load(sys.stdin)["devices"].items() if "iOS" in k for p in ps if p["name"].startswith("iPhone")]
print(next((p for p in phones if p["name"] in ("iPhone 16 Pro", "iPhone 15 Pro")), phones[0])["udid"])')
echo "$device"
xcrun simctl boot "$device"
xcodebuild -quiet -project SFC.xcodeproj -scheme SFC -configuration Debug \
  -destination "platform=iOS Simulator,id=$device" -derivedDataPath build build
xcrun simctl bootstatus "$device" -b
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
capture order 5
capture expense 5
capture stats 5
capture history 5
xcrun simctl ui "$device" appearance dark
capture dark 5
