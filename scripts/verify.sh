#!/bin/sh
# Cek sebelum tiap pembaruan: tes logika SakuCore + build app untuk Simulator.
# Pakai: ./scripts/verify.sh
set -eu
cd "$(dirname "$0")/.."

# Kunci server tidak di-commit; buat versi kosong (sinkron mati) bila belum ada.
[ -f Saku/App/ServerSecrets.swift ] || grep -v '^//' scripts/ServerSecrets.example.swift.txt > Saku/App/ServerSecrets.swift

echo "▶ Tes SakuCore"
(cd SakuCore && swift test)

echo "▶ Build app (Simulator)"
xcodebuild -project Saku.xcodeproj -scheme Saku \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO build -quiet

echo "✓ Semua cek lolos"
