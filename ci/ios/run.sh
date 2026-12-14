#!/usr/bin/env bash
# Runs on a fresh hosted macOS runner. No private material is stored in the checkout.
set -euo pipefail
umask 077
: "${ASC_PRIVATE_KEY:?}" "${ASC_KEY_ID:?}" "${ASC_ISSUER_ID:?}"
: "${IOS_P12:?}" "${IOS_P12_PASSWORD:?}" "${IOS_PROFILE:?}" "${RUNNER_TEMP:?}"
private=$(mktemp -d "$RUNNER_TEMP/marchkov.XXXXXXXX")
keychain="$private/signing.keychain-db"
profile=
cleanup() {
  if [[ -n "$profile" ]]; then rm -f "$profile"; fi
  security delete-keychain "$keychain" >/dev/null 2>&1 || true
  rm -rf "$private"
}
trap cleanup EXIT
export API_PRIVATE_KEYS_DIR="$private"
export ASC_KEY_PATH="$private/AuthKey_${ASC_KEY_ID}.p8"
export EXPORT_DIR="$private/export"
printf '%s\n' "$ASC_PRIVATE_KEY" > "$ASC_KEY_PATH"
printf '%s' "$IOS_P12" | base64 -D > "$private/signing.p12"
printf '%s' "$IOS_PROFILE" | base64 -D > "$private/profile.mobileprovision"
unset ASC_PRIVATE_KEY IOS_P12 IOS_PROFILE

security cms -D -i "$private/profile.mobileprovision" -o "$private/profile.plist"
app_id=$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:application-identifier' "$private/profile.plist")
[[ "$app_id" == '3B84D2645W.variantconst.marchkov-ios' ]]
uuid=$(plutil -extract UUID raw "$private/profile.plist")
[[ "$uuid" =~ ^[A-Fa-f0-9-]{36}$ ]]
profiles="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
mkdir -p "$profiles"
if [[ ! -e "$profiles/$uuid.mobileprovision" ]]; then
  profile="$profiles/$uuid.mobileprovision"
  cp "$private/profile.mobileprovision" "$profile"
fi

password=$(openssl rand -hex 32)
security create-keychain -p "$password" "$keychain"
security unlock-keychain -p "$password" "$keychain"
security set-keychain-settings -lut 3600 "$keychain"
security import "$private/signing.p12" -k "$keychain" -P "$IOS_P12_PASSWORD" -T /usr/bin/codesign
unset IOS_P12_PASSWORD
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$keychain" >/dev/null
# Preserve the existing search list and make the temporary identity available to Xcode.
existing=()
while IFS= read -r item; do
  existing+=("$item")
done < <(security list-keychains -d user | sed -E 's/^[[:space:]]*"//; s/"$//' | grep -vF "$keychain")
security list-keychains -d user -s "$keychain" "${existing[@]}"
security find-identity -v -p codesigning "$keychain" | grep -F 'Apple Distribution:' | grep -F '3B84D2645W'
xcodebuild -exportArchive -archivePath build/ios/archive/Runner.xcarchive \
  -exportPath "$EXPORT_DIR" -exportOptionsPlist ci/ios/ExportOptions.plist
unzip -q "$EXPORT_DIR"/*.ipa -d "$private/verify"
app="$private/verify/Payload/Runner.app"
codesign --verify --deep --strict "$app"
codesign -dv --verbose=4 "$app" 2>&1 | grep -Fx 'TeamIdentifier=3B84D2645W'
[[ $(plutil -extract CFBundleIdentifier raw "$app/Info.plist") == variantconst.marchkov-ios ]]
[[ $(plutil -extract CFBundleShortVersionString raw "$app/Info.plist") == "$VERSION" ]]
[[ $(plutil -extract CFBundleVersion raw "$app/Info.plist") == "$NUMBER" ]]
python3 ci/ios/store.py
