#!/bin/bash
# Doppelklick am Mac: baut Umzug.ipa (iPhone) und Umzug-Mac.dmg (Programm am Mac).
# Die IPA ist unsigniert. Signiert wird sie erst beim Aufspielen, zum Beispiel mit AltStore oder Sideloadly.
set -euo pipefail
cd "$(dirname "$0")"
rm -rf build Payload dmg Umzug.ipa Umzug-Mac.dmg
xcodebuild -quiet -project Umzug.xcodeproj -scheme Umzug -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
mkdir Payload
cp -R build/Build/Products/Release-iphoneos/Umzug.app Payload/
zip -qry Umzug.ipa Payload
rm -rf Payload
xcodebuild -quiet -project Umzug.xcodeproj -scheme UmzugMac -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath build CODE_SIGN_IDENTITY=- build
mkdir dmg
ditto build/Build/Products/Release/Umzug.app dmg/Umzug.app
ln -s /Applications dmg/Programme
hdiutil create -quiet -volname "Umzug" -srcfolder dmg -format UDZO -ov Umzug-Mac.dmg
rm -rf dmg
echo "Fertig: $(pwd)/Umzug.ipa und Umzug-Mac.dmg"
