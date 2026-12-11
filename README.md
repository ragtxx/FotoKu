# FotoKu

Editor foto native untuk iPhone (SwiftUI), dibuat dari nol dengan nama, tampilan, ikon, dan stiker orisinal.
Berjalan sepenuhnya offline: tanpa iklan, analitik, atau pustaka pihak ketiga.

> Status: dalam pengerjaan (Fase 1 dari 6). Dokumen ini dilengkapi di Fase 6.

## Cara membangun ulang (ringkas)

Build dilakukan oleh GitHub Actions (runner macOS), bukan di komputer Anda:

1. Buka tab **Actions** di repo ini, pilih **Build IPA**, klik **Run workflow**.
2. Setelah hijau, unduh `FotoKu.ipa` dari halaman **Releases** (rilis `latest`) atau dari artifact run tersebut (berupa ZIP; ekstrak dulu).
3. Pasang dengan Sideloadly (lihat `INSTALL.md`, tersedia di Fase 6).

IPA yang dihasilkan **tidak bertanda tangan**; penandatanganan terjadi saat Anda memasangnya dengan Apple ID Anda sendiri.

## Struktur proyek

```
App/        titik masuk aplikasi
Features/   Editor, Filters, Text, Stickers, Draw, Crop
Core/       Render, History, Storage
Resources/  Assets.xcassets, Localizable.xcstrings
Tests/      unit test
project.yml XcodeGen (membuat FotoKu.xcodeproj saat build)
```

## Lisensi dan asal-usul

Semua kode dan aset di repo ini orisinal. Daftar fitur terinspirasi dari fungsi editor foto sejenis, tetapi tidak ada kode, gambar, ikon, stiker, font berlisensi, teks, nama, atau logo dari aplikasi lain yang disalin.
