# Saku

> Untuk pengembang/AI: baca [HANDOFF.md](HANDOFF.md) dulu.

Aplikasi pencatat keuangan iOS untuk bank, e-wallet, dan PayLater Indonesia, dengan pencatatan otomatis dari notifikasi lewat Shortcuts.

## Struktur

- `SakuCore/` – logika murni yang bisa dites tanpa simulator (`swift test`):
  - `AmountParser` – baca "Rp15.000", "IDR 15,000.00", dll.
  - `NotificationParser` – baca nominal, arah (masuk/keluar), merchant; abaikan promo
  - `Categorizer` – tebak kategori dari merchant (Indomaret, GoFood, PLN, …)
  - `TransferMatcher` – deteksi top up / transfer antar akun supaya tidak tercatat dobel
  - `InstallmentPlanner` – jadwal cicilan PayLater (bunga flat) & jatuh tempo
  - `Fingerprint` – cegah notifikasi yang sama tercatat dua kali
- `Saku/` – aplikasi SwiftUI + SwiftData:
  - `Intents/` – action Shortcuts "Catat dari Notifikasi" dan "Catat Cepat"
  - `Services/` – `CaptureService` (alur otomatis), `PaymentService` (transfer, cicilan), `BillReminders` (H-3, H-1, hari H)
  - `Views/` – Home, detail kartu, PayLater/cicilan, kotak "Perlu Dicek", panduan Shortcuts

## Menjalankan

```bash
open Saku.xcodeproj
```

Tes logika inti:

```bash
cd SakuCore && swift test
```

Ganti `PRODUCT_BUNDLE_IDENTIFIER` (`com.example.saku`) dan pilih Team di Signing sebelum dipasang ke iPhone.

## Belum dikerjakan

- Template untuk BCA, Mandiri, BNI, OVO, DANA, ShopeePay, PayLater (perlu contoh teks notifikasi asli; GoPay, Jago, BRImo, QRIS, Tokopedia Card sudah ada)
- App Group agar data bisa dipakai widget
- Widget "Tagihan minggu ini"
- Budget bulanan, tabungan/aset
