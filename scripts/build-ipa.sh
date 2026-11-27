#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

command -v xcodegen >/dev/null || { echo "Install XcodeGen: brew install xcodegen"; exit 1; }

xcodegen generate

rm -rf build
xcodebuild \
  -project Villife.xcodeproj \
  -scheme Villife \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build/derived \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  build

APP="build/derived/Build/Products/Release-iphoneos/Villife.app"
mkdir -p build/Payload
cp -R "$APP" build/Payload/
(cd build && zip -qry Villife-unsigned.ipa Payload)
echo "Done: build/Villife-unsigned.ipa"
