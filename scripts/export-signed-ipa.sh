#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

TEAM_ID="${1:?Usage: export-signed-ipa.sh TEAM_ID [development|ad-hoc|app-store-connect]}"
METHOD="${2:-development}"

command -v xcodegen >/dev/null || { echo "Install XcodeGen: brew install xcodegen"; exit 1; }

xcodegen generate
rm -rf build
mkdir -p build

cat > build/ExportOptions.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>${METHOD}</string>
  <key>teamID</key><string>${TEAM_ID}</string>
  <key>signingStyle</key><string>automatic</string>
  <key>stripSwiftSymbols</key><true/>
</dict>
</plist>
PLIST

xcodebuild archive \
  -project Villife.xcodeproj \
  -scheme Villife \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath build/Villife.xcarchive \
  -allowProvisioningUpdates \
  DEVELOPMENT_TEAM="$TEAM_ID"

xcodebuild -exportArchive \
  -archivePath build/Villife.xcarchive \
  -exportOptionsPlist build/ExportOptions.plist \
  -exportPath build/export \
  -allowProvisioningUpdates

echo "Done: build/export/Villife.ipa"
