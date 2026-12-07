#!/bin/sh
# Cek sebelum tiap pembaruan: tes logika SakuCore + build app untuk Simulator.
# Pakai: ./scripts/verify.sh
set -eu
cd "$(dirname "$0")/.."

echo "▶ Tes SakuCore"
(cd SakuCore && swift test)

echo "▶ Build app (Simulator)"
xcodebuild -project Saku.xcodeproj -scheme Saku \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO build -quiet

echo "✓ Semua cek lolos"
