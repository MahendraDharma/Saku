#!/bin/sh
# Build Release & pasang ke iPhone yang terhubung (kabel / Wi-Fi yang sama).
# Pakai: ./scripts/install-iphone.sh [UDID]
# Data di iPhone tidak hilang: app ditimpa, database SwiftData tetap.
set -eu
cd "$(dirname "$0")/.."
DEVICE="${1:-00008120-000C390C3A2A601E}"

./scripts/verify.sh

echo "▶ Build Release untuk $DEVICE"
xcodebuild -project Saku.xcodeproj -scheme Saku -configuration Release \
  -destination "id=$DEVICE" -derivedDataPath build build -quiet

echo "▶ Pasang"
xcrun devicectl device install app --device "$DEVICE" build/Build/Products/Release-iphoneos/Saku.app
echo "✓ Terpasang. Buka Saku di iPhone."
