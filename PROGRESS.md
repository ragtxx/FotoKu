# PROGRESS — FotoKu (editor foto ala PicSay Pro untuk iPhone)

Terakhir diperbarui: 2026-12-11 (WIB)

## Posisi sekarang
- **Fase 1 — kerangka hijau**: kode dan workflow sudah ditulis, **belum pernah dibangun di CI**.
- Penghalang: GitHub belum tersambung ke sesi Claude (pengguna sedang membuat akun GitHub, repo `FotoKu`, dan menyambungkannya).
- Langkah berikutnya: sambungkan repo (`add_repo` akses push), dorong kode, tunggu CI hijau, baca log, perbaiki.

## Jawaban pengguna (Langkah 0)
| Kolom | Jawaban |
|---|---|
| iPhone / iOS | iOS 26 atau lebih baru |
| Komputer | Windows |
| Apple ID | Biasa (gratis), tanpa Apple Developer Program |
| Akun GitHub | Belum punya; dipandu membuatnya |
| Repo publik | Ya (publik) |
| Nama aplikasi | FotoKu |

## Keputusan teknis
- Target iOS 16.0 (tetap sesuai spesifikasi; iPhone pengguna iOS 26+ jelas kompatibel). Dibuat dengan SDK Xcode terbaru di runner.
- Swift 5 (SWIFT_VERSION 5.0), SwiftUI, tanpa pustaka pihak ketiga. UIKit hanya bila perlu (kanvas/gestur).
- Bundle ID `app.fotoku.editor`. Hanya iPhone, potret dan lanskap.
- Proyek dibuat oleh XcodeGen (`project.yml`); `FotoKu.xcodeproj` dan `Config/FotoKu-Info.plist` dihasilkan saat build dan tidak di-commit.
- CI: GitHub Actions, runner `macos-26` (arm64; Xcode default 26.6, iOS SDK 26.x; XcodeGen dipasang lewat Homebrew). Action: `actions/checkout@v7`, `actions/upload-artifact@v7` (dicek 2026-12-11 lewat tag di GitHub).
- Release: workflow memperbarui Release `latest` (pra-rilis) di setiap push ke `main`, dan membuat Release versi untuk tag `v*` atau lewat input `release_tag` pada Run workflow.
- Ikon: sementara dibuat dengan Pillow (orisinal); diganti generator Core Graphics di Fase 5.
- Instal: Windows + Sideloadly + Apple ID gratis (kedaluwarsa tiap 7 hari).

## Fase
- [x] Langkah 0 — cek lingkungan dan tanya pengguna
- [ ] Fase 1 — kerangka hijau (menunggu GitHub)
- [ ] Fase 2 — inti editor
- [ ] Fase 3 — alat Tahap 1
- [ ] Fase 4 — alat Tahap 2
- [ ] Fase 5 — poles dan uji
- [ ] Fase 6 — rilis, README.md, INSTALL.md

## Masalah terbuka
1. GitHub belum tersambung (lihat Posisi sekarang).
2. Belum diketahui apakah aplikasi GitHub Claude boleh mendorong file `.github/workflows/*` (butuh izin `workflows`). Bila ditolak, pengguna menempel file workflow lewat situs GitHub (Add file > Create new file).
3. Belum diketahui apakah log CI bisa dibaca dari sesi (`gh run view --log-failed`). Bila tidak, minta pengguna menempel log gagal.

## Tautan run CI
(belum ada)

## Catatan lingkungan kerja Claude
- Tidak ada Mac, Xcode, atau Swift di lingkungan Claude; kode tidak bisa dikompilasi lokal. Semua kompilasi lewat GitHub Actions.
- Proxy GitHub sesi hanya melayani repo yang di-attach; push tag ditolak (tag dan Release dibuat oleh workflow atau lewat API).
- APK yang dilampirkan pengguna **tidak dibuka, tidak disalin, tidak dimasukkan ke repo** (aturan clean-room, bagian 3 prompt).
