#!/bin/bash
# Baut „Better Trackpad.app“ mit dem Xcode-Projekt und packt sie als ZIP nach dist/.
set -euo pipefail
cd "$(dirname "$0")/.."

APP="dist/Better Trackpad.app"

xcodebuild -quiet -project BetterTrackpad.xcodeproj -scheme BetterTrackpad \
  -configuration Release -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath build/DerivedData.noindex build

rm -rf dist
mkdir -p dist
ditto "build/DerivedData.noindex/Build/Products/Release/Better Trackpad.app" "$APP"
codesign --verify --deep --strict "$APP"

ditto -c -k --keepParent "$APP" dist/BetterTrackpad.zip
