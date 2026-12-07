# Spesifikasi desain Valas (belum masuk Figma)

Dipakai saat batas Figma MCP sudah pulih. Semua memakai variabel & komponen yang ada (lihat HANDOFF §9).

## 01 · Home — tambahan
- **Valas Panel** — tepat di bawah panel "Sisa uang" (frame `4:36`), gaya sama: fill `color/surface`,
  radius `radius/22`, padding 18, jarak 12.
  - Header: "Valas" (Headline) · kanan "≈ Rp3.188.250" (Subheadline, text-secondary)
  - Baris per mata uang (dipisah Divider `color/divider`):
    - kiri: "USD 150,00" (Title 3) / "BCA USD" (Caption, secondary)
    - kanan: "≈ Rp2.370.000" (Subheadline) / "Kurs Rp15.800 · 8 Des 2026" (Caption, secondary)
    - "SGD 67,30" / "blu SGD" / "≈ Rp818.250" / "Kurs Rp12.158 · 2 Des 2026"
  - Dua Button/Small berdampingan: "Tukar valas", "Atur kurs"
- **Kartu valas** di Card Stack (`4:85`): klon Account Card, Provider "BCA", Kind "Valas · USD",
  Balance "USD 150,00", Name "BCA USD", gradien biru tua (#0060AF → #003361).

## 07 · Tukar Valas (sheet, pola seperti 04 `5:344`)
- Nav: Batal · **Tukar Valas** · Simpan
- Grup "DARI": Form Row Akun "BCA · Tabungan Utama" (chevron) · Form Row Dibayar "Rp1.580.000"
- Grup "KE": Form Row Akun "BCA USD" (chevron) · Form Row Diterima "USD 100,00"
- Grup tanpa judul: Form Row Tanggal "8 Des 2026, 10.15" · Form Row Kurs "1 USD = Rp15.800" (tanpa chevron)
- Footnote: "Tidak dihitung sebagai pengeluaran. Kursnya disimpan untuk menghitung nilai valas dalam Rupiah."

## 08 · Kurs Valas (sheet)
- Nav: Batal · **Kurs Valas** · Simpan
- Grup: Form Row "1 USD" → "Rp15.800" + caption "Dari transaksi tukar · 8 Des 2026";
  Form Row "1 SGD" → "Rp12.158" + caption "Diisi manual · 2 Des 2026"
- Footnote: "Otomatis diperbarui setiap Anda mencatat tukar valas; bisa juga diisi manual dari kurs bank Anda."
- Status kosong: "Belum ada rekening valas" (ikon dolar).

## 02 · Detail Kartu — varian valas
Sama dengan `4:157`, semua nominal "USD …"; tambahkan Stat Row "Setara Rupiah" → "≈ Rp2.370.000".
