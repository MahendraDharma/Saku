# Saku — Design System v2 (draf)

Disusun dengan skill **ui-ux-pro-max** (MIT, nextlevelbuilder) — `--design-system` untuk
"personal finance expense tracker mobile app dark mode banking" + pencarian `product`, `color`, `chart`,
`ux` dan `--stack swiftui`. Hasil skill disesuaikan untuk app iPhone (bukan landing page): pola
"Product Demo", font Google (IBM Plex) dan efek kaca tebal **tidak dipakai**.

Mockup: `design/redesign/mockup.html` (buka di browser).

## Arah gaya

| Dari skill | Keputusan untuk Saku |
|---|---|
| Personal Finance Tracker → *Glassmorphism + Dark Mode (OLED)*, sekunder *Minimalism* | Latar hitam OLED + kartu minimalis. Kaca (blur) **hanya** untuk elemen melayang: tab bar, tombol +, sheet. |
| Palet "calm blue + success green + alert red + chart accents" | Ungu merek (dari logo) tetap jadi aksen; biru hanya untuk grafik; hijau = uang masuk; merah = bahaya/telat, **bukan** setiap pengeluaran. |
| IBM Plex Sans | Tetap **SF Pro** (teks) + **SF Pro Rounded** (nominal) — bawaan iOS, mendukung Dynamic Type. |
| Motion "subtle" (300–400 ms) | Animasi pendek 200–300 ms, hormati *Reduce Motion*. |

## Warna (token semantik — jangan hex langsung di view)

| Token | Hex | Pakai untuk | Kontras |
|---|---|---|---|
| `bg` | `#000000` | latar layar | — |
| `surface` | `#121318` | kartu/panel | — |
| `surface2` | `#1C1E26` | tombol sekunder, baris dalam kartu | — |
| `elevated` | `#262935` | chip, input | — |
| `border` | `white 8%` | garis tepi kartu | — |
| `text` | `#F5F6F8` | teks utama | 18:1 pada surface |
| `textSecondary` | `#A3A8B5` | label, keterangan | 7.6:1 pada surface (lama `#8E8E93` 5.6:1) |
| `brand` | `#6D6AF0` | isi tombol utama, tab aktif (latar) | putih di atasnya 4.6:1 |
| `brandText` | `#9B99FF` | teks/ikon ungu di latar gelap | 6.9:1 |
| `income` | `#34D399` | uang masuk (+), saldo naik | 9.8:1 |
| `warning` | `#FBBF24` | perlu dicek, jatuh tempo ≤ 3 hari | 11:1 |
| `danger` | `#F87171` | telat bayar, hapus | 6.3:1 |
| `chart1…4` | `#60A5FA #A78BFA #F472B6 #FBBF24` | kategori di grafik | + label teks |

Aturan: arti tidak boleh hanya dari warna (skill: *Color Only*) → nominal selalu pakai tanda `+`/`−`,
status selalu ada ikon + teks.

## Tipografi (Dynamic Type)

| Peran | SwiftUI | Catatan |
|---|---|---|
| Judul layar | `.largeTitle.bold()` | |
| Nominal besar | `.system(.largeTitle, design: .rounded).bold()` + `monospacedDigit()` | ganti `size: 36` tetap |
| Nominal baris | `.system(.body, design: .rounded).weight(.semibold)` | |
| Label | `.subheadline` / `.footnote` | min. 13 pt di ukuran bawaan |

Skill (`swiftui`, *Support Dynamic Type*, severity High): hindari `.font(.system(size:))` untuk teks.

## Spasi, bentuk, sentuhan

- Skala 4/8: 4 · 8 · 12 · 16 · 24 · 32. Jarak antar-bagian 24, dalam kartu 16.
- Radius: 12 (chip/input) · 16 (baris) · 24 (kartu) — sudut `continuous`.
- Target sentuh ≥ 44 × 44 pt (tombol bulat lama 40 pt → 44 pt).
- Umpan balik tekan 80–150 ms (opacity 0.7) + haptic ringan untuk simpan/konfirmasi.

## Navigasi (perubahan terbesar)

Sekarang semua fitur ada di satu halaman panjang + menu `⋯`. Usul: **tab bar 4 + tombol tambah**
(skill: *Bottom nav ≤ 5*, *deep linking*):

1. **Beranda** — ringkasan bulan, perlu dicek, akun.
2. **Aktivitas** — semua transaksi per hari, filter akun/kategori, cari.
3. **＋** (tengah) — tambah transaksi.
4. **Tagihan** — PayLater, cicilan, jatuh tempo.
5. **Lainnya** — valas & kurs, pencatat otomatis, uji automation, pengaturan.

## Komponen inti

- **Kartu saldo (hero)**: sisa uang bulan ini, masuk/terpakai, bilah progres "terpakai dari pemasukan",
  tombol sembunyikan saldo.
- **Kotak Perlu dicek**: daftar 1–2 notifikasi teratas langsung dengan tombol Masuk/Keluar (tanpa
  membuka layar lain) + "Lihat semua".
- **Aksi cepat**: Transfer · Tukar valas · Kurs (chip 44 pt).
- **Kartu (ala Apple Wallet — dipertahankan, permintaan pengguna)**: tumpukan `CardStack` (intip 64 pt, kartu
  terakhir penuh 85,6 × 54) dikelompokkan **Bank & e-wallet · PayLater · Valas** dengan total di judul grup;
  grup bisa dilipat. Valas: saldo asli + ≈ Rupiah. PayLater: utang, jatuh tempo, bilah pemakaian limit.
  Gambar kartu pilihan pengguna (`CardArt`) tetap; tanpa gambar → warna penyedia, tanpa logo bank.
  **Tukar kartu (permintaan pengguna):** ketuk kartu di belakang → naik ke depan; geser kartu depan ke bawah
  (> 50 pt) → pindah ke belakang; geser ke atas → kartu paling belakang maju; geser kecil → kembali. Kartu depan
  mengikuti jari saat digeser; animasi spring ±0,3 s (tanpa animasi bila Reduce Motion), haptic ringan saat
  berpindah. Urutan disimpan ke `Account.sortOrder` per grup. Aksesibilitas: aksi VoiceOver "Jadikan kartu depan".
  Prototipe: `mockup.html` (bisa dicoba di browser).
- **Pengeluaran per kategori**: bar horizontal urut terbesar (skill `chart`: *Compare Categories*), label
  nominal di setiap bar.
- **Baris transaksi**: ikon kategori dalam lingkaran, merchant, akun · jam, nominal `+`/`−`.

## Checklist sebelum rilis (dari `pro-rules.md` skill)

- [ ] Tidak ada emoji sebagai ikon (pakai SF Symbols; "Selamat datang 👋" → teks saja)
- [ ] Semua tombol ikon punya `accessibilityLabel`
- [ ] Kontras teks ≥ 4.5:1, ikon bermakna ≥ 3:1
- [ ] Dynamic Type sampai XXL tidak memotong nominal (pakai `minimumScaleFactor` hanya di hero)
- [ ] Reduce Motion dihormati
- [ ] Safe area: tab bar & tombol + tidak menutupi konten terakhir
