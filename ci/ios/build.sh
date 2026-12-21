#!/usr/bin/env bash
set -euo pipefail
export FLUTTER_SWIFT_PACKAGE_MANAGER=false
xcodebuild -version
cp ci/ios/pubspec.lock pubspec.lock
flutter pub get --enforce-lockfile
flutter test --no-pub
flutter build ipa --release --no-pub --no-codesign --build-name="$VERSION" --build-number="$NUMBER"
app=build/ios/archive/Runner.xcarchive/Products/Applications/Runner.app
[[ $(plutil -extract CFBundleIdentifier raw "$app/Info.plist") == variantconst.marchkov-ios ]]
[[ $(plutil -extract CFBundleShortVersionString raw "$app/Info.plist") == "$VERSION" ]]
[[ $(plutil -extract CFBundleVersion raw "$app/Info.plist") == "$NUMBER" ]]
plutil -lint "$app/PrivacyInfo.xcprivacy"

# An older compiler can archive successfully while omitting the Duo bridge.
symbols=$(xcrun nm -u "$app/Runner" | xcrun swift-demangle)
for api in 'UIView.reservedRegions(kind:' 'UITraitCollection.systemTraitsAffectingVerticalBarEdge'; do
  if ! grep -Fq "$api" <<< "$symbols"; then
    echo "::error::Missing native Duo API in the archive: $api"
    exit 1
  fi
done
echo "Verified native Duo divider and side bar in $VERSION ($NUMBER)."
