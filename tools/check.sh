#!/bin/bash
# Runs one check, such as testTyping, on a simulated iPhone 15 Pro Max and leaves the pictures in out/shots-testTyping.zip.
set -uo pipefail
test=$1
mkdir -p out
# By name: the list also has a runtime for one single newer iPhone. Another Mac can say another one, like RUNTIME=iOS-27-3.
runtime=com.apple.CoreSimulator.SimRuntime.${RUNTIME:-iOS-27-2}
phone=$(xcrun simctl create Tester com.apple.CoreSimulator.SimDeviceType.iPhone-15-Pro-Max "$runtime") || { xcrun simctl list; exit 1; }
echo "iPhone 15 Pro Max on $runtime: $phone"
xcrun simctl boot "$phone"
xcodebuild build-for-testing -project KeyboardTest.xcodeproj -scheme KeyboardTest -destination "id=$phone" -derivedDataPath build-sim \
  CODE_SIGN_IDENTITY=- CODE_SIGNING_ALLOWED=YES > out/test-build.log 2>&1 \
  || { grep -E "error:" out/test-build.log | sort -u | head -40; tail -20 out/test-build.log; exit 1; }
xcrun simctl bootstatus "$phone" -b > /dev/null
# English and emoji only: a new simulator copies the Mac's own languages, and then the globe key goes around between those.
xcrun simctl spawn "$phone" defaults write -g AppleLanguages -array en-US
xcrun simctl spawn "$phone" defaults write -g AppleLocale -string en_US
xcrun simctl spawn "$phone" defaults write -g AppleKeyboards -array "en_US@sw=QWERTY;hw=Automatic" "emoji@sw=Emoji"
xcrun simctl shutdown "$phone"; xcrun simctl bootstatus "$phone" -b > /dev/null
xcrun simctl ui "$phone" appearance dark
# The simulator hides the keyboard on screen when it thinks the Mac's own is connected.
defaults write com.apple.iphonesimulator ConnectHardwareKeyboard -bool false
xcrun simctl io "$phone" recordVideo --codec=h264 --force "out/film-$test.mov" > /dev/null 2>&1 & film=$!
xcodebuild test-without-building -project KeyboardTest.xcodeproj -scheme KeyboardTest -destination "id=$phone" -derivedDataPath build-sim \
  -only-testing:"Checks/Checks/$test" -resultBundlePath Checks.xcresult > out/test.log 2>&1
result=$?
kill -INT $film; wait $film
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
(cd out && zip -qr "shots-$test.zip" shots && rm -r shots && for log in *.log; do mv "$log" "$test-$log"; done)
exit $result
