#!/bin/bash
# Signs the app with an App Store Connect key and sends it to TestFlight. Apple keeps the certificate, this Mac only borrows it.
# Needs KEY (the text of the .p8), KEY_ID, ISSUER_ID and TEAM_ID, and BUILD, a number that goes up every time.
set -euo pipefail
for name in KEY KEY_ID ISSUER_ID TEAM_ID BUILD; do [ -n "${!name:-}" ] || { echo "::error::$name is empty"; exit 1; }; done
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
(umask 077; printf '%s\n' "$KEY" > "$work/key.p8")
archive=$work/KeyboardTest.xcarchive group=group.com.yhirsh.keyboardtest

run() { # quiet, unless it fails
  "$@" > "$work/log" 2>&1 || { grep -iE "error" "$work/log" | sort -u | head -30; tail -15 "$work/log"; exit 1; }
}
run xcodebuild -project KeyboardTest.xcodeproj -scheme KeyboardTest -configuration Release -destination 'generic/platform=iOS' \
  -archivePath "$archive" CURRENT_PROJECT_VERSION="$BUILD" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" archive

# The export signs with the entitlements it finds, and an unsigned archive has none.
app=$archive/Products/Applications/KeyboardTest.app
codesign -f -s - --generate-entitlement-der --entitlements Keyboard/Keyboard.entitlements "$app/PlugIns/TestKeyboard.appex"
codesign -f -s - --generate-entitlement-der --entitlements Share/Share.entitlements "$app/PlugIns/ShareToMac.appex"
codesign -f -s - --generate-entitlement-der --entitlements App/App.entitlements "$app"

send() { # export: make the signed app here. upload: hand it to TestFlight.
  cat > "$work/options.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>$1</string>
  <key>signingStyle</key><string>automatic</string>
  <key>teamID</key><string>$TEAM_ID</string>
  <key>manageAppVersionAndBuildNumber</key><false/>
  <key>testFlightInternalTestingOnly</key><true/>
</dict></plist>
PLIST
  run xcodebuild -exportArchive -archivePath "$archive" -exportPath "$work/$1" -exportOptionsPlist "$work/options.plist" \
    -allowProvisioningUpdates -authenticationKeyPath "$work/key.p8" -authenticationKeyID "$KEY_ID" -authenticationKeyIssuerID "$ISSUER_ID"
}
send export
unzip -q "$work"/export/*.ipa -d "$work/signed"
for each in KeyboardTest.app KeyboardTest.app/PlugIns/TestKeyboard.appex KeyboardTest.app/PlugIns/ShareToMac.appex; do
  codesign -d --entitlements - --xml "$work/signed/Payload/$each" 2> /dev/null | grep -q "$group" || { echo "::error::Signing dropped the App Group from $each"; exit 1; }
  echo "$each: signed, App Group kept"
done
send upload
echo "Build $BUILD is on its way to TestFlight"
