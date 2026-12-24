#!/usr/bin/env bash
# Takes the App Store pictures (Features/Store.feature), in English and
# Italian, on an iPhone and an iPad at the same time, and saves them without
# alpha in appstore/screenshots/<language>/, numbered in upload order.
#
#   IPHONE_ID=<udid> IPAD_ID=<udid> scripts/store-screenshots.sh
#
# The sizes App Store Connect takes: iPhone 1206x2622 (iPhone 17), iPad
# 2064x2752 (iPad Pro 13-inch). Light mode, default text size, 9:41.
# WORK_DIR: where to build and keep the logs (default: build/store).
set -euo pipefail
cd "$(dirname "$0")/.."
: "${IPHONE_ID:?simulator UDID of an iPhone 17}" "${IPAD_ID:?simulator UDID of an iPad Pro 13-inch}"
WORK="${WORK_DIR:-build/store}"
mkdir -p "$WORK"
WORK="$(cd "$WORK" && pwd)"

common=(-project tmt.xcodeproj -scheme tmt -derivedDataPath "$WORK/derived"
        -skipPackagePluginValidation -skipMacroValidation CODE_SIGNING_ALLOWED=NO)

prepare() {
    xcrun simctl boot "$1" 2>/dev/null || true
    xcrun simctl bootstatus "$1" >/dev/null
    xcrun simctl ui "$1" appearance light
    xcrun simctl ui "$1" content_size large
    xcrun simctl status_bar "$1" override --time 9:41 --batteryState charged --batteryLevel 100 \
        --cellularMode active --cellularBars 4 --wifiBars 3
}
restore() {
    xcrun simctl status_bar "$IPHONE_ID" clear || true
    xcrun simctl status_bar "$IPAD_ID" clear || true
}
trap restore EXIT

take() {  # <udid> <name>
    rm -rf "$WORK/$2" "$WORK/$2.xcresult"
    mkdir -p "$WORK/$2"
    TEST_RUNNER_CUCUMBER_TAGS=store TEST_RUNNER_TMT_PICTURES_DIR="$WORK/$2" \
        xcodebuild test-without-building "${common[@]}" \
        -destination "platform=iOS Simulator,id=$1" -only-testing:tmtUITests \
        -parallel-testing-enabled NO -resultBundlePath "$WORK/$2.xcresult" > "$WORK/$2.log" 2>&1
}

prepare "$IPHONE_ID" & first=$!
prepare "$IPAD_ID" & second=$!
xcodebuild build-for-testing "${common[@]}" -destination "generic/platform=iOS Simulator" \
    ONLY_ACTIVE_ARCH=YES ARCHS=arm64 > "$WORK/build.log" 2>&1 || { tail -30 "$WORK/build.log"; exit 1; }
wait "$first"; wait "$second"

take "$IPHONE_ID" iphone-63 & first=$!
take "$IPAD_ID" ipad-13 & second=$!
failed=0
wait "$first" || failed=1
wait "$second" || failed=1
if [ "$failed" = 1 ]; then
    grep -hE "error:|' failed \(" "$WORK"/iphone-63.log "$WORK"/ipad-13.log | head -20 || true
    echo "failed; logs in $WORK"; exit 1
fi

for device in iphone-63 ipad-13; do
    for language in en it; do
        mkdir -p "appstore/screenshots/$language"
        for picture in "$WORK/$device/$language"-*.png; do
            cp "$picture" "appstore/screenshots/$language/$device-$(basename "$picture" .png | cut -c4-).png"
        done
    done
done
swift scripts/strip-alpha.swift appstore/screenshots/*/*.png
