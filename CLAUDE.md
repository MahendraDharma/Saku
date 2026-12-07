# Saku — instruksi untuk Claude

- **Sebelum mengerjakan apa pun, baca `HANDOFF.md`** (status, arsitektur, alur pencatatan, format notifikasi,
  lisensi, Figma, troubleshooting). Perbarui bagian Status & Log keputusan di sana setelah selesai bekerja.
- Berkomunikasi dengan pengguna dalam Bahasa Indonesia.
- Logika baru yang bisa dites → taruh di `SakuCore` + tambahkan tes; jalankan `cd SakuCore && swift test`.
- Verifikasi app: `xcodebuild -project Saku.xcodeproj -scheme Saku -destination 'generic/platform=iOS Simulator' -derivedDataPath build CODE_SIGNING_ALLOWED=NO build`.
- Jangan salin kode dari repo AGPL/GPL/tanpa lisensi; jangan simpan teks OTP; jangan bundel logo/desain kartu bank di app
  (gambar kartu hanya dari pilihan pengguna sendiri — lihat `CardArt.swift`).
