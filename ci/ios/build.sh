#!/usr/bin/env bash
set -euo pipefail
export FLUTTER_SWIFT_PACKAGE_MANAGER=false
cp ci/ios/pubspec.lock pubspec.lock
flutter pub get --enforce-lockfile
flutter test --no-pub
flutter build ipa --release --no-pub --no-codesign --build-name="$VERSION" --build-number="$NUMBER"
app=build/ios/archive/Runner.xcarchive/Products/Applications/Runner.app
[[ $(plutil -extract CFBundleIdentifier raw "$app/Info.plist") == variantconst.marchkov-ios ]]
[[ $(plutil -extract CFBundleShortVersionString raw "$app/Info.plist") == "$VERSION" ]]
[[ $(plutil -extract CFBundleVersion raw "$app/Info.plist") == "$NUMBER" ]]
plutil -lint "$app/PrivacyInfo.xcprivacy"
