#!/bin/bash
# Doppelklick am Mac: baut Umzug.ipa (iPhone) und Umzug-Mac.zip (Helfer am Mac).
# Die IPA ist unsigniert. Signiert wird sie erst beim Aufspielen, zum Beispiel mit AltStore oder Sideloadly.
set -euo pipefail
cd "$(dirname "$0")"
rm -rf build Payload Umzug.ipa Umzug-Mac.zip
xcodebuild -quiet -project Umzug.xcodeproj -scheme Umzug -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
mkdir Payload
cp -R build/Build/Products/Release-iphoneos/Umzug.app Payload/
zip -qry Umzug.ipa Payload
rm -rf Payload
xcodebuild -quiet -project Umzug.xcodeproj -scheme UmzugMac -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath build CODE_SIGN_IDENTITY=- build
ditto -c -k --keepParent build/Build/Products/Release/Umzug.app Umzug-Mac.zip
echo "Fertig: $(pwd)/Umzug.ipa und Umzug-Mac.zip"
