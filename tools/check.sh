#!/bin/bash
# Runs the checks on a simulated iPhone 15 Pro Max and leaves the pictures in out/shots.zip.
set -uo pipefail
mkdir -p out
# By name: the list also has a runtime for one single newer iPhone.
runtime=com.apple.CoreSimulator.SimRuntime.iOS-27-2
phone=$(xcrun simctl create Tester com.apple.CoreSimulator.SimDeviceType.iPhone-15-Pro-Max "$runtime") || { xcrun simctl list; exit 1; }
echo "iPhone 15 Pro Max on $runtime: $phone"
xcrun simctl boot "$phone"
xcodebuild build-for-testing -project KeyboardTest.xcodeproj -scheme KeyboardTest -destination "id=$phone" -derivedDataPath build-sim \
  CODE_SIGN_IDENTITY=- CODE_SIGNING_ALLOWED=YES > out/test-build.log 2>&1 \
  || { grep -E "error:" out/test-build.log | sort -u | head -40; tail -20 out/test-build.log; exit 1; }
xcrun simctl bootstatus "$phone" -b > /dev/null
xcrun simctl ui "$phone" appearance dark
# The simulator hides the keyboard on screen when it thinks the Mac's own is connected.
defaults write com.apple.iphonesimulator ConnectHardwareKeyboard -bool false
# Adds our keyboard next to Apple's two, as if it was done in Settings.
xcrun simctl install "$phone" build-sim/Build/Products/Debug-iphonesimulator/KeyboardTest.app
xcrun simctl spawn "$phone" defaults write -g AppleKeyboards -array "en_US@sw=QWERTY;hw=Automatic" "he_IL@sw=Hebrew;hw=Automatic" com.yhirsh.keyboardtest.keyboard
xcodebuild test-without-building -project KeyboardTest.xcodeproj -scheme KeyboardTest -destination "id=$phone" -derivedDataPath build-sim \
  -resultBundlePath Checks.xcresult > out/test.log 2>&1
result=$?
grep -E "Test Case .*(passed|failed)|error:" out/test.log | sort -u | head -30
xcrun xcresulttool export attachments --path Checks.xcresult --output-path shots
python3 - <<'PY'
import json, os, shutil
os.makedirs('out/shots', exist_ok=True)
for test in json.load(open('shots/manifest.json')):
    for a in test['attachments']:
        stem, ext = os.path.splitext(a.get('suggestedHumanReadableName', a['exportedFileName']))
        shutil.copy('shots/' + a['exportedFileName'], 'out/shots/' + stem.split('_')[0] + ext)
        if ext == '.txt' and stem.startswith(('verdict', 'typed')): print(stem.split('_')[0] + ':', open('shots/' + a['exportedFileName']).read())
PY
(cd out && zip -qr shots.zip shots && rm -r shots)
exit $result
