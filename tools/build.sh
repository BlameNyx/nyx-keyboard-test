#!/bin/bash
# Builds out/KeyboardTest.ipa. It has no certificate and no profile, but it does carry the App Group request:
# a plain unsigned build drops it, and then a signing service can't know that the app needs one.
set -euo pipefail
mkdir -p out
if ! xcodebuild -project KeyboardTest.xcodeproj -scheme KeyboardTest -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build > out/build.log 2>&1; then
  grep -E "error:" out/build.log | sort -u | head -40 | sed -E 's/^/::error::/' || true
  tail -25 out/build.log
  exit 1
fi
rm -rf Payload out/KeyboardTest.ipa && mkdir Payload && cp -R build/Build/Products/Release-iphoneos/KeyboardTest.app Payload/
app=Payload/KeyboardTest.app share=Payload/KeyboardTest.app/PlugIns/ShareToMac.appex keyboard=Payload/KeyboardTest.app/PlugIns/TestKeyboard.appex
# From the inside out: signing the app seals the keyboard in it.
codesign -f -s - --generate-entitlement-der --entitlements Keyboard/Keyboard.entitlements "$keyboard"
codesign -f -s - --generate-entitlement-der --entitlements Share/Share.entitlements "$share"
codesign -f -s - --generate-entitlement-der --entitlements App/App.entitlements "$app"
for each in "$keyboard" "$share" "$app"; do
  codesign -d --entitlements - --xml "$each" 2> /dev/null | grep -q group.com.yhirsh.keyboardtest || { echo "::error::No App Group in $each"; exit 1; }
done
zip -qry out/KeyboardTest.ipa Payload
ls -lh out/KeyboardTest.ipa
