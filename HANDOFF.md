# HANDOFF — Saku

> **Baca file ini dulu sebelum mengerjakan apa pun di proyek Saku.**
> Isinya: status, arsitektur, keputusan, pengetahuan hasil riset, jebakan, dan langkah berikutnya.
> Perbarui bagian "Status" dan "Log keputusan" setiap selesai satu pekerjaan.

Terakhir diperbarui: 2026-12-08

---

## 1. Ringkasan produk

Saku = aplikasi iOS pencatat keuangan ala *Worthful*, untuk Indonesia.
- Kartu untuk bank (BCA, Mandiri, BRI, BNI, blu, Jago, SeaBank, Jenius), e-wallet (GoPay, OVO, DANA,
  ShopeePay, LinkAja), PayLater (GoPay Later, SPayLater, Kredivo, Akulaku), kartu kredit, tunai.
- **Fitur utama:** pencatatan otomatis dari notifikasi bank/e-wallet memakai automation Shortcuts iOS 27
  "Saat saya menerima notifikasi dari <app>" → action App Intent **"Catat dari Notifikasi"**.
- **PayLater:** cicilan (bunga flat) + pengingat H-3, H-1, hari H jam 09:00; pembayaran dari rekening
  otomatis menandai cicilan lunas.
- Pengguna berkomunikasi dalam **Bahasa Indonesia**.

## 2. Status (per 2026-12-08)

| Bagian | Status |
|---|---|
| SakuCore (logika murni) | ✅ 64 tes lolos (`cd SakuCore && swift test`) |
| App SwiftUI + SwiftData | ✅ build sukses; jalan di simulator dengan data demo (`-demo`) |
| Simulator | 🟡 runtime iOS 27 terpasang (iPhone 15). Home + panel Valas + layout Tukar Valas terverifikasi; ketik nominal → Simpan belum terverifikasi (Mac 8 GB terlalu lambat, input keyboard tidak masuk) |
| Figma | ✅ 6 layar + komponen; pengguna sedang meninjau |
| Desain v2 (`design/redesign`) → SwiftUI | 🟡 diterapkan, build + 64 tes lolos; **belum dilihat di simulator** (simulator macet di logo Apple) — cek di iPhone |
| Desain Figma → SwiftUI | ✅ Keenam layar Figma (01–06) sudah diterapkan & dilihat di simulator. Belum diuji: ketukan tombol & isi nominal (simulator terlalu lambat) |
| Pengingat masa pasang (profil 7 hari) | ✅ build & tes lolos; profil asli terbaca (habis Selasa 15 Des 2026 02.12). Belum terlihat di iPhone — perlu dipasang ulang sekali |
| Uji di iPhone asli dengan notifikasi nyata | ❌ belum — **prioritas setelah simulator** |

## 3. Cara menjalankan

**Setiap pembaruan:** `./scripts/verify.sh` (tes SakuCore + build Simulator), lalu `./scripts/install-iphone.sh`
(verify + build Release + pasang ke iPhone; data di iPhone tetap). CI GitHub Actions (`.github/workflows/tests.yml`)
menjalankan `swift test` hanya bila `SakuCore/**` berubah — hemat menit macOS di repo privat.

```bash
cd /Users/apple/Documents/Project/Saku/SakuCore && swift test
cd /Users/apple/Documents/Project/Saku && xcodebuild -project Saku.xcodeproj -scheme Saku \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
```
- Bundle id `com.mahendradharma.saku`, Team `2B2QPT542H` (Personal Team gratis → profil berlaku 7 hari).
- **Pasang ke iPhone pengguna ("Mahenn", iPhone 15, UDID 00008120-000C390C3A2A601E):**
  ```bash
  xcodebuild -project Saku.xcodeproj -scheme Saku -configuration Release -destination 'id=00008120-000C390C3A2A601E' -derivedDataPath build -allowProvisioningUpdates build
  xcrun devicectl device install app --device 00008120-000C390C3A2A601E build/Build/Products/Release-iphoneos/Saku.app
  ```
  Bila "No Accounts": profil mungkin tetap sudah dibuat — cek `~/Library/Developer/Xcode/UserData/Provisioning Profiles`
  lalu build ulang tanpa `-allowProvisioningUpdates`. App berhenti terbuka setelah profil kedaluwarsa → pasang ulang.
  Saku membaca tanggal habisnya sendiri dari `embedded.mobileprovision` dan mengingatkan (lihat Log keputusan 2026-12-08 "Masa pasang").
- `project.pbxproj` ditulis tangan (objectVersion 77, `PBXFileSystemSynchronizedRootGroup`): file baru di
  folder `Saku/` otomatis ikut ter-build, tidak perlu mendaftarkannya.
- **Data demo (DEBUG):** launch argument `-demo` → `DemoData.seedIfRequested` (Saku/App/DemoData.swift)
  **menghapus semua data** lalu mengisi akun BCA/blu/GoPay, "BCA USD", "blu SGD", GoPay Later, contoh transaksi,
  tukar Rp1.580.000 → USD 100, kurs SGD 12.158, cicilan PayLater, dan 2 item "Perlu Dicek".
- **Buka layar langsung (DEBUG):** tambahkan `-screen bank|valas|paylater|review|bills|guide|automation|add|add-paylater` saat launch.
  `-cardArt <folder>` (berisi bca.png/blu.png) memasang gambar kartu ke akun demo BCA & blu
  (`HomeView.openRequestedScreen`). Jauh lebih andal daripada scroll/tap di simulator yang lambat.
- **Simulator di Mac 8 GB:** tool `launch` sering timeout. Pakai:
  ```bash
  xcrun simctl install EF916F27-E98E-4DC3-9DBF-839F39C5AE87 build/Build/Products/Debug-iphonesimulator/Saku.app
  xcrun simctl launch --terminate-running-process EF916F27-E98E-4DC3-9DBF-839F39C5AE87 com.example.saku -demo
  ```
  Aktivasi app ±30 dtk; ketukan pertama setelah ganti layar sering hilang; saat load tinggi input keyboard tidak
  diproses sama sekali — tutup app lain dulu.

## 4. Arsitektur

```
Saku/
├─ SakuCore/                 Swift package lokal (iOS 18 / macOS 15, swift-tools 6.0, Swift Testing)
│  ├─ Provider.swift         enum Provider + ProviderKind (isLiability), warna, kata kunci sebutan
│  ├─ AmountParser.swift     "Rp1.250.000,00" → Int64; classifiedAmounts() membedakan nominal vs SALDO
│  ├─ NotificationParser.swift  NotificationInput → ParseOutcome (transaction/fragment/ignored/unrecognized)
│  ├─ Templates.swift        format asli per aplikasi (GoPay, Jago, BRImo, QRIS, Tokopedia Card) — dari KAYA (MIT)
│  ├─ Pairing.swift          FragmentPairing (GoPay merchant + Jago nominal, 120 dtk) + DateInference (tahun)
│  ├─ Currency.swift         Currency (kode, desimal, format "USD 1.250,50"), FX (ke Rupiah, kurs tersirat)
│  ├─ Fingerprint.swift      FNV-1a; DuplicatePolicy (exact / possibleDuplicate / new)
│  ├─ Categorizer.swift      kategori dari merchant (aturan berurutan, batas kata)
│  ├─ TransferMatcher.swift  pasangkan 2 sisi transfer (arah berlawanan, akun beda, ≤15 mnt, biaya 0–2.500)
│  ├─ InstallmentPlanner.swift  jadwal cicilan bunga flat; sisa pembulatan di cicilan terakhir
│  └─ InstallExpiry.swift    baca ExpirationDate dari embedded.mobileprovision; jadwal pengingat masa pasang
├─ Saku/
│  ├─ Models/Models.swift    @Model Account(numberHints, currencyCode) · ExchangeRate(code, rupiahPerUnit) · LedgerEntry(fingerprint, textFingerprint, reference)
│  │                         · Installment · PendingCapture(kind, parsedAmount, parsedMerchant, pairKey)
│  ├─ Services/CaptureService.swift  alur otomatis (lihat §5) + confirm() untuk "Perlu Dicek"
│  ├─ Services/PaymentService.swift  transfer, rencana cicilan, bayar, hapus pasangan transfer
│  ├─ Services/BillReminders.swift   notifikasi lokal "installment-<id>-<hari>"
│  ├─ Services/InstallExpiryReminders.swift  notifikasi "app-expiry-<yyyyMMddHHmm UTC>-<h2|h1|3h>"
│  ├─ Intents/Intents.swift  CaptureNotificationIntent (Sumber, Isi, Judul, Subjudul, Tanggal), QuickLogIntent
│  ├─ App/Theme.swift        token desain Figma (warna, radius, font nominal) + komponen bersama
│  ├─ App/CardArt.swift      gambar kartu pilihan pengguna: potong ke rasio 85,6×54, JPEG ≤1200 px, cache
│  ├─ App/DemoData.swift     DEBUG: `-demo` (isi data contoh), `-screen …` (buka layar langsung)
│  └─ Views/                 Home, CardViews, AccountDetail, FormViews, OtherViews (Perlu Dicek, Tagihan, Panduan)
```

Konvensi model:
- Akun kewajiban (PayLater/kartu kredit): **saldo negatif = utang**.
- Transfer = dua `LedgerEntry` dengan `transferGroupID` sama; tidak dihitung sebagai pemasukan/pengeluaran riil.
- Nama `LedgerEntry` (bukan `Transaction`) untuk menghindari bentrok dengan `SwiftUI.Transaction`;
  `SakuCore.Category` selalu ditulis lengkap.
- **Valas:** setiap akun punya `currencyCode` (default "IDR"). Semua `Int64` nominal = **satuan terkecil mata uang
  akunnya** (Rupiah utuh, sen USD, yen). Format selalu lewat `account.format()` / `entry.formatted()` — jangan
  `Rupiah.format` untuk nominal akun. Satu akun per mata uang (mis. "BCA USD", "BCA SGD"); valas hanya untuk
  provider berjenis bank. Total di Home dikonversi ke Rupiah memakai `ExchangeRate` (manual atau kurs tersirat
  dari tukar valas); valas tanpa kurs tidak dijumlah dan diberi peringatan.
- Tukar valas = dua entri kategori `.exchange` dengan `transferGroupID` sama (bukan pemasukan/pengeluaran riil).
  `TransferMatcher` hanya memasangkan mata uang yang sama. Cicilan PayLater & Catat Cepat hanya akun Rupiah.
- `SourceOption` (AppEnum) harus punya rawValue **sama persis** dengan `Provider` — jika menambah Provider,
  tambahkan juga di `SourceOption` dan `caseDisplayRepresentations` (AppIntents butuh literal).

## 5. Alur pencatatan (CaptureService.capture)

1. `NotificationParser.parse(input)`:
   - OTP → `.ignored(.otp)` — **tidak pernah disimpan** (bahkan tidak ke "Perlu Dicek").
   - gagal/tidak berhasil/dibatalkan (kecuali refund) → `.ignored(.failed)`; diproses/pending → `.ignored(.pending)`.
   - perantara (transfer ke Tabungan by Jago, "tanya jago", Jago "you've received") → `.ignored(.intermediate)`.
   - Template per aplikasi dicoba dulu, lalu parser generik berbasis kata kunci.
   - Promo tanpa kata transaksi → `.ignored(.promo)`; info saldo saja → `.ignored(.informational)`.
2. Duplikat (`DuplicatePolicy`):
   - teks + tanggal notifikasi sama → duplikat pasti, diabaikan.
   - teks sama, tanggal beda ≤ 90 dtk, **atau tanggal tidak dikirim** → "Perlu Dicek" sebagai *kemungkinan duplikat*.
   - teks sama, selisih > 90 dtk → transaksi baru (dua kali beli kopi yang sama tetap tercatat).
3. Potongan (`.fragment`): GoPay "berhasil membayar transaksimu di X" (merchant) + Jago "You've paid Rp… with GoPay"
   (nominal) dipasangkan ≤ 120 dtk → dicatat di akun GoPay. Jika nominal Jago sama dengan pembayaran GoPay yang
   baru tercatat → dianggap cermin, diabaikan. Potongan yang belum berpasangan tampil di "Perlu Dicek".
4. Akun untuk sumber belum ada / keyakinan < 0.6 → "Perlu Dicek" dengan hasil baca (tombol
   "Catat: Pengeluaran" / "Pemasukan" satu ketukan).
5. Akun dipilih berdasarkan penyedia **dan mata uang** hasil baca (notifikasi tanpa Rp tapi ada "USD 25,00" →
   akun valas USD penyedia itu). Jika teks berisi Rp **dan** valas **dan** kata valas/kurs/tukar → transaksi tukar
   valas: sisi Rupiah di akun IDR, sisi valas di akun valas (penyedia sama dulu), kurs disimpan.
6. Catat → nomor tujuan cocok `Account.numberHints` akun lain → kategori transfer/top up/bayar utang →
   `TransferMatcher` → cocokkan pembayaran cicilan PayLater (nominal sama, menyebut nama PayLater, ≤ 20 hari).

## 6. Pengetahuan: Shortcuts trigger "Notification" (iOS 27)

- Variabel *Notification* punya properti **Title, Subtitle, Body/Message, Date** (+ app). Saku meminta keempatnya.
- Wajib **Run Immediately**; matikan "Notify When Run"/"Ask Before Running".
- **Pilih properti variabel dari daftar**; mengetik "Notification" sebagai teks literal = yang terkirim teks itu.
- **Jangan pakai filter judul/isi** di trigger dulu (laporan bug di beta) — saring di Saku saja.
- Belum terverifikasi: apakah jalan saat iPhone terkunci; apakah satu notifikasi bisa memicu dua kali
  (karena itu ada dedup teks+tanggal).
- Shortcuts tidak punya try/catch/antrian — Saku berjalan lokal jadi aman; satu perangkat per akun bank
  supaya tidak dobel (pelajaran my-money-went-bot).

## 7. Pengetahuan: format notifikasi Indonesia

Sumber: KAYA (MIT, format asli), Lumi & Catet.in (ide saja). Detail regex ada di `Templates.swift`.

| Sumber | Format | Hasil |
|---|---|---|
| GoPay | `bayar Rp12.000 ke X[ pake GoPay Tabungan by Jago].` | pengeluaran, merchant X |
| GoPay | `berhasil membayar transaksimu di X` (tanpa Rp) | potongan merchant |
| Jago | `You've paid Rp37.000 with GoPay` | potongan nominal |
| Jago | `You've received …` | abaikan (perantara) |
| GoPay | GoPay Coins / check-in / klaim | promo |
| BRImo | wajib ada `berhasil`; `Transfer dari … nomor rekening tujuan XXXX0509 sebesar Rp…` | pengeluaran + nomor tujuan |
| BRImo | `BRIVA 8877…` | pengeluaran; jika VA = VA top-up e-wallet sendiri → top up |
| BRImo | `Pembelian QRIS` | pengeluaran |
| E-wallet | `QRIS … diterima` / tanpa judul `Rp… di X` | pemasukan (terima QRIS) |
| Tokopedia Card | `transaksi pakai Tokopedia Card … senilai Rp… di X pada dd/mm` | pengeluaran; tahun ditebak (≥ 2 hari di depan → tahun lalu). Pakai sumber Kartu Kredit/Lainnya |
| Bank umum (Lumi/Catet.in) | `Transaksi Debit … Rp50.000 di X … Saldo Rp1.250.000` | nominal pertama = transaksi, "Saldo Rp" = saldo akhir |
| BCA (Lumi) | label `Merchant:/Penerima:/Pengirim:`, `No. Ref` | pihak lawan & referensi |

Kata yang diabaikan (promo, dari KAYA): check-in, klaim, hadiah, bonus, voucher, promo, diskon, gratis, S&K,
paket data, aktifkan, ambil coins, dapetin, jangan sampai, beli sekarang, cashback hingga, s/d.
"Promo hemat diterapkan" di dalam transaksi nyata tetap dicatat.

Valas (generik, **belum diverifikasi dengan notifikasi asli**): "USD 25,00", "US$12.5", "S$20", "100.00 USD";
"Saldo USD …" = saldo. Format notifikasi rekening valas BCA/blu belum diketahui — minta contoh asli.

**Perlu contoh asli dari pengguna** untuk: BCA, Mandiri (Livin'), BNI, OVO, DANA, ShopeePay, SPayLater,
Kredivo, Akulaku. Minta pengguna screenshot/salin notifikasi (sensor nomor) lalu tambahkan template + tes.

## 8. Lisensi & aturan

- KAYA (MIT) & my-money-went-bot (MIT): boleh dipakai dengan atribusi → `THIRD_PARTY_NOTICES.md`.
- Catet.in (AGPL), dime & Squirrel (GPL-3), EasyTrack/Lumi/wallet-expense-tracking-ios (tanpa lisensi):
  **ide saja, jangan salin kode**.
- Jangan meniru desain kartu/logo bank; kartu generik dengan warna merek.
- Jangan pernah menyimpan teks OTP. Contoh teks di tes adalah karangan.

## 9. Figma

- File "Saku – UI/UX": https://www.figma.com/design/huQy0j2Bfif4gIMu2VS0wo
- Halaman: Layar (0:1), Komponen (2:2). Variabel koleksi "Saku" (color/*, space/*, radius/*), 10 text style (Inter).
- Komponen: Status Bar 3:3, Account Card 3:15, Stat Row 3:28, Entry Row 3:31, Bill Row 3:42, Form Row 3:48,
  Button 3:59, FAB 3:60, Circle Button 3:63, Segmented 3:68, ikon di frame 2:33.
- Layar: 01 Home 4:2, 02 Detail Kartu 4:157, 03 Detail PayLater 5:208, 04 Tambah Transaksi PayLater 5:344,
  05 Perlu Dicek 6:337, 06 Pencatat Otomatis 6:396.
- **Batas pemakaian:** akun Figma pengguna paket Starter; pada 2026-12-08 kena batas jumlah panggilan MCP
  ("tool call limit on the Starter plan") saat menambah desain Valas. Desain Valas (panel Valas di Home, kartu
  "BCA USD", layar Tukar Valas, layar Kurs Valas) **belum ada di Figma** — spesifikasinya di `design/valas-spec.md`.
- **Sumber spesifikasi tanpa kuota Figma:** skrip `use_figma` yang membangun file ini ada di transkrip sesi
  0514bccd (token warna/radius/teks, komponen, tiap layar). Token sudah dipindah ke `Saku/App/Theme.swift`
  — pakai itu, jangan hardcode warna.
- Jebakan Figma MCP: SF Pro tidak ter-render di server → pakai Inter (iOS tetap SF Pro); paint bervariabel +
  opacity tidak berlaku → pakai solid tanpa variabel; frame auto-layout perlu `primaryAxisSizingMode = AUTO`.

## 10. Troubleshooting

| Gejala | Penyebab / solusi |
|---|---|
| Tidak ada yang tercatat | Automation tidak "Run Immediately"; parameter diisi teks literal bukan properti variabel; akun sumber belum ada (cek "Perlu Dicek") |
| Transaksi kedua yang identik hilang | Tanggal Notifikasi tidak diisi di automation → masuk "kemungkinan duplikat" |
| Nominal salah = saldo | Cek `AmountParser.isBalancePrefix`; tambah tes dengan teks asli |
| Top up tercatat pengeluaran + pemasukan | TransferMatcher gagal (selisih > 15 mnt / biaya > 2.500) atau `numberHints` belum diisi |
| GoPay via Jago dobel | Pastikan automation Jago & GoPay sama-sama aktif; pemasangan butuh ≤ 120 dtk |
| Build error "ambiguous Category/Transaction" | Pakai `SakuCore.Category`, `LedgerEntry` |
| Simulator tidak ada | Pasang runtime iOS di Xcode → Settings → Components |
| Nominal desimal terbaca ribuan (USD 1.5 → 15) | AmountField sengaja memakai locale perangkat agar pemisah desimal = tombol keypad; jangan paksa `id_ID` |
| Ketikan masuk ke field yang salah / tidak muncul | Lag simulator (Mac 8 GB), bukan bug app |

## 11. Langkah berikutnya (urut prioritas)

1. Uji interaksi di iPhone asli (simulator Mac 8 GB terlalu lambat): Tambah Transaksi PayLater → "Perkiraan
   cicilan" muncul & tersimpan; tombol Bayar/Transfer di Detail; tombol di Perlu Dicek. Tukar Valas: isi Rp1.580.000 → USD 100, cek baris "1 USD = Rp15.800",
   Simpan, cek panel Valas Home; cek layar Kurs Valas & "Setara Rupiah" di detail akun valas.
2. Pengguna meninjau Figma → terapkan desain ke SwiftUI (Home, Detail Kartu, PayLater, Perlu Dicek, Panduan).
   Lalu uji di iPhone asli dengan notifikasi nyata.
3. Kumpulkan contoh notifikasi asli → template BCA, Mandiri, BNI, OVO, DANA, ShopeePay, SPayLater, Kredivo.
4. Fitur "Aturan" (ide Catet.in): kondisi → set kategori/merchant/arah/blokir.
5. Rekonsiliasi saldo memakai `balanceAfter`.
5b. Gambar kartu: editor potong (geser/zoom) — sekarang dipotong tengah otomatis; uji PhotosPicker di iPhone.
6. Valas: kurs otomatis dari internet (butuh sumber kurs + izin pengguna; jangan scraping situs bank),
   template notifikasi valas BCA/blu setelah ada contoh asli, desain layar Valas di Figma.
7. Kebijakan retensi `rawText` (mis. hapus setelah 30 hari), App Group + widget "Tagihan minggu ini", budget.
8. Salin baris copyright KAYA ke THIRD_PARTY_NOTICES.md sebelum rilis.

## 12. Log keputusan

- 2026-12-07 — Scaffold SwiftUI+SwiftData+AppIntents; logika murni di SakuCore.
- 2026-12-08 — Figma dulu, baru Xcode (permintaan pengguna).
- 2026-12-08 — Riset GitHub; terapkan: filter OTP/gagal/pending, template KAYA, pasangan GoPay+Jago,
  dedup berbasis tanggal + "kemungkinan duplikat", nominal vs saldo, nomor rekening sendiri,
  intent menerima subjudul & tanggal, tombol catat satu ketukan, status per sumber.
- 2026-12-08 — Fitur valas (permintaan pengguna: BCA & blu punya rekening valas): akun per mata uang, nominal
  dalam satuan terkecil, Tukar Valas, Kurs (manual/tersirat), panel Valas di Home, parser nominal valas.
- 2026-12-08 — Figma kena batas paket Starter → UI valas langsung di SwiftUI (permintaan pengguna "Langsung ke
  SwiftUI"): ValasPanel (total + baris per mata uang + "Kurs belum diatur"), `RateText`, AmountField dengan label,
  prefix mata uang, placeholder, ketuk seluruh baris, locale perangkat. DemoData `-demo` untuk simulator.
- 2026-12-08 — Desain Figma diterapkan ke SwiftUI tanpa memanggil Figma (kuota Starter): spesifikasi diambil dari
  skrip pembuatnya. `Theme.swift` = token + komponen (Panel, StatRow, CircleIcon, FABLabel, SakuButtonStyle,
  BillRow). Home & Detail memakai header kustom (navigation bar disembunyikan). Perlu Dicek & Panduan pindah dari
  List ke ScrollView+Panel (hapus lewat tombol tong sampah, bukan swipe). `-screen` launch arg untuk cek layar.
- 2026-12-08 — Layar 04 Tambah Transaksi: nominal besar di tengah (`BigAmountField`), segmented, grup Akun/Kategori/
  Merchant/Tanggal, grup PayLater, dan bagian baru "Perkiraan cicilan" + total bunga (oranye). Tetap memakai Form
  (warna grouped bawaan mode gelap sudah sama dengan token Figma).
- 2026-12-08 — Kartu seperti Worthful (referensi: screenshot IMG_6713–6718 di folder Project). Worthful tampaknya
  membundel gambar kartu asli per produk bank. Saku TIDAK membundel (merek dagang bank → risiko ditolak App Store);
  sebagai gantinya pengguna memilih gambar kartunya sendiri (Tambah Akun → "Tampilan kartu", atau Detail → ⋯ →
  "Tampilan kartu"). `Account.cardImageData` (externalStorage). Semua kartu kini berasio kartu asli; tumpukan
  memperlihatkan 64 pt per kartu. Tanpa gambar → tampilan standar warna penyedia.
- 2026-12-08 — Repo GitHub privat MahendraDharma/Saku; pengguna satu-satunya kontributor (tanpa Co-Authored-By).
  App dipasang di iPhone 15 pengguna (Release, Personal Team).
- 2026-12-08 — Logo: konsep A "Kantong" (saku berisi kartu hijau + koin emas, latar ungu accent) dipasang ke AppIcon
  dengan varian dark & tinted. Alternatif B "Tumpukan kartu" dan C "Koin S" ada di `design/icon/out`; render ulang:
  `swift design/icon/IconRenderer.swift design/icon/out`. PNG AppIcon harus tanpa alpha.
- 2026-12-08 — Putaran bug 1: (a) bunga cicilan kini tercatat di tanggal pembelian, bukan tanggal simpan;
  (b) `LedgerEntry.planID` menautkan pembelian PayLater + bunga ke cicilannya — menghapus pembelian ikut menghapus
  bunga & cicilan yang belum dibayar serta pengingatnya; (c) hapus akun → pasangan transfer di akun lain dilepas
  (`PaymentService.deleteAccount`); (d) biaya admin transfer jadi entri pengeluaran terpisah (dulu ikut dianggap
  transfer sehingga tidak terhitung); statistik memakai `isInternalMovement`; (e) Catat Cepat menolak nominal ≤ 0.
  Ditambah `scripts/verify.sh`, `scripts/install-iphone.sh`, CI `tests.yml`.
- 2026-12-08 — Bug dari iPhone pengguna: notifikasi myBCA "Financial Diary" ("You spent IDR 200,360.00 at Account
  Transfer.") tidak dikenali ("spent" bukan kata kunci → keyakinan 0,4 → Perlu Dicek). Ditambah template
  `mybca.diary.spent` (+ dugaan `received`, belum ada contoh asli), kata "spent", kategori Transfer untuk
  "Account Transfer". Panduan: tips bila automation tidak jalan. 8 konsep logo di `design/icon/out/pilihan-logo.png`.
- 2026-12-08 — Uji & indikator automation. iOS tidak mengizinkan app melihat automation yang terpasang, jadi
  bukti satu-satunya adalah saat automation jalan: `CaptureNotificationIntent` mencatat setiap panggilan ke
  `AutomationMonitor` (UserDefaults `automationLog`, maks. 50, hanya ringkasan hasil — tanpa teks notifikasi/OTP;
  logika di `SakuCore/AutomationLog.swift`). Home: chip "● Otomatis aktif/sepi/belum aktif" (hijau = jalan ≤7 hari).
  Layar `AutomationTestView` (Home → chip, menu ⋯ → Uji automation, atau Panduan): Tes langsung (tunggu panggilan
  berikutnya setelah "Mulai tes"), status per sumber, riwayat 10 terakhir, dan "Uji teks notifikasi" (parse tanpa
  menyimpan, menunjukkan akan tercatat / Perlu Dicek / diabaikan).
- 2026-12-08 — Laporan "automation blu tidak jalan". Data iPhone dibaca via `devicectl device copy from
  --domain-type appDataContainer` (hanya baca): akun blu ada (provider blu), parser blu benar (tes `BluTests`),
  tapi riwayat automation **tidak punya satu pun run blu** sementara myBCA jalan 2× → masalah di automation
  Shortcuts blu (pemicu/Run Immediately/action), bukan di Saku. Sekalian: sampel asli myBCA "You received IDR
  200,360.00 at Miscellaneous category." — akhiran " category" dibuang, Miscellaneous/Others → tanpa merchant.
- 2026-12-08 — **Ingat jawaban masuk/keluar.** Pilihan Pemasukan/Pengeluaran di Perlu Dicek (item `.review`) disimpan
  sebagai *bentuk* notifikasi (`NotificationShape`: nominal → `<rp>`, angka/sensor/HURUF BESAR → `<nama>`) di
  UserDefaults `learnedPatterns` (`LearnedPatternStore`, maks. 300). `CaptureService` memakai ingatan hanya bila
  keyakinan parser < 0.6 (hasil 0.85, template "learned"); jawaban terbaru menang; cocok persis atau Jaccard ≥ 0.85
  dengan sumber sama. Daftar + tombol lupakan di Uji Automation → "Format yang diingat". Juga: template blu
  "Transfer Rp X ke NAMA berhasil" (keluar) dan myBCA "You received … from X at Y category." (merchant = X).
  Rencana sinkron ke server victus via Tailscale Funnel menunggu: Tailscale di Mac offline & keputusan pengguna.
- 2026-12-08 — **Server pola (victus).** `server/patterns/server.py` (Python stdlib + SQLite, port 8787 lokal,
  systemd --user `saku-patterns.service`), dibuka lewat **Tailscale Funnel** → HP tidak perlu Tailscale.
  Bearer key (`~/.config/saku-patterns/env` di victus), rate limit 60/menit/IP, tolak bentuk berisi angka.
  `POST /v1/votes`, `POST /v1/forget`, `GET /v1/mine?device=` (pulih setelah pasang ulang), `GET /v1/patterns`
  (format bersama: ≥ `SAKU_MIN_DEVICES`=2 perangkat & ≥80% setuju — cegah satu jawaban salah/iseng).
  App: `PatternSync` (saat app aktif & setelah menjawab/menghapus), id perangkat acak; capture tetap pakai
  salinan lokal (jawaban sendiri dulu, lalu format bersama). URL+kunci di `Saku/App/ServerSecrets.swift`
  (gitignored; `verify.sh` membuat versi kosong = sinkron mati). Pasang: `./scripts/deploy-server.sh`.
  Tes server: `cd server/patterns && python3 -m unittest test_server`.
  **Terpasang 2026-12-08** di `https://victus.tail05ccdb.ts.net:10000/saku` (path baru di Funnel port 10000;
  port 443/8443 dan 10000 `/`, `/pf`, `/jlpt` milik layanan lain di victus — JANGAN diubah). Sinkron pertama
  dari iPhone sukses. App sinkron saat dibuka (`.task`) + saat kembali aktif.
  Catatan: Wi-Fi 10.11.x.x memblokir Tailscale (control plane timeout, UDP mati) — deploy dari jaringan lain.
- 2026-12-08 — **Masa pasang (permintaan pengguna).** Personal Team → profil berlaku 7 hari, lalu app tak bisa dibuka.
  `SakuCore/InstallExpiry.swift`: `ProvisioningProfile.parse(Data)` mencari potongan `<?xml … </plist>` di dalam
  bungkus CMS lalu membaca `ExpirationDate` (+ `CreationDate`/`Name`/`TeamName`; sertifikat & UDID tidak dibaca);
  `InstallExpiry.reminders` = H-2 & H-1 pukul 09.00 + 3 jam sebelum habis (yang lewat dibuang, maks. 3 → aman dari
  batas 64 notifikasi). Tes memakai profil sintetis. App: `InstallExpiryReminders.refresh()` saat dibuka & kembali
  aktif — hapus semua request berawalan `app-expiry-` yang tidak cocok dengan profil sekarang, jadwalkan ulang
  (setelah pasang ulang pengingat lama hilang). Pengingat cicilan `installment-…` tidak disentuh. Home:
  `InstallExpiryBanner` saat ≤ 2 hari (oranye), merah saat ≤ 6 jam/habis, berisi tanggal + cara pasang ulang.
  Panduan (Pencatat Otomatis): bagian "Masa pasang app". Simulator/tanpa profil → fitur diam.
- 2026-12-08 — **Usulan UI/UX v2 (draf, belum diterapkan).** Dibuat dengan skill ui-ux-pro-max (MIT,
  nextlevelbuilder; hanya dipakai untuk mencari panduan, tidak ada kodenya di repo). Hasil: `design/redesign/MASTER.md`
  (token warna/tipografi/spasi, navigasi tab bar Beranda·Aktivitas·＋·Tagihan·Lainnya, checklist aksesibilitas) dan
  mockup 4 layar `design/redesign/mockup.html` + `mockup.png` (Beranda, Aktivitas baru, Perlu dicek, Tambah transaksi).
  Revisi atas permintaan pengguna: kartu ala Apple Wallet (CardStack) dipertahankan — Beranda bagian "Kartu",
  dikelompokkan Bank & e-wallet · PayLater · Valas (grup bisa dilipat) dengan total per grup (layar 5).
  Tukar urutan kartu: ketuk kartu belakang → ke depan; geser kartu depan turun/naik (prototipe interaktif di mockup.html).
  Menunggu persetujuan pengguna sebelum mengubah SwiftUI.
- 2026-12-08 — **UI v2 diterapkan ke SwiftUI** (disetujui pengguna). `Theme.swift`: token baru (warna MASTER.md, radius
  12/16/24, nominal Dynamic Type rounded). `RootView`: tab bar melayang Beranda·Aktivitas·＋·Tagihan·Lainnya (FAB lama dihapus).
  Baru: `ActivityView` (semua transaksi per hari, cari, filter akun, bar kategori bulan ini), `MoreView` (isi menu ⋯ lama).
  Beranda: hero ringkasan + bilah terpakai, kotak Perlu dicek dengan tombol Masuk/Keluar langsung, aksi cepat, `WalletStack`
  per grup (Valas bisa dilipat, `@AppStorage("valasCollapsed")`). **Tukar kartu: tekan-tahan ±0,25 dtk lalu geser** (beda dari
  mockup yang geser langsung) supaya geser biasa tetap menggulir halaman; ketuk kartu belakang → ke depan; urutan → `sortOrder`.
  Perlu dicek: pilih Masuk/Keluar + sakelar "Ingat format ini" (`CaptureService.confirm(remember:)`) + Simpan.
  Tambah transaksi: papan angka sendiri (`AmountKeypad` di Formatting.swift; Rupiah "000", valas sen "00"), grid kategori 4 kolom,
  chip akun + saldo; bagian PayLater/cicilan tidak berubah logikanya.
