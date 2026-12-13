# PROGRESS — FotoKu (editor foto ala PicSay Pro untuk iPhone)

Terakhir diperbarui: 2026-12-13 (WIB)

## Posisi sekarang
- **Fase 1 — kerangka hijau**: kode, workflow, dan paket ZIP sudah siap (cabang `main`, commit `22b3f18`), tetapi **belum pernah dibangun di CI** karena GitHub belum tersambung ke sesi Claude.
- **Fase 2 — inti editor**: kode sudah ditulis lengkap di cabang lokal `fase-2` (belum dikompilasi, belum di-push). Isinya: model data non-destruktif, riwayat Undo/Redo, mesin render (Core Image), penyimpanan proyek, beranda "Proyek Saya", editor dengan kanvas zoom/geser, panel warna, putar/cermin, riwayat, ekspor (Foto, bagikan, berkas), tes unit, job tes simulator + tangkapan layar di workflow.
- Aturan: Fase 2 **tidak di-push** sebelum Fase 1 hijau di CI (sesuai prompt: "Jangan lanjut sebelum CI hijau").
- Penghalang tunggal: GitHub belum tersambung (dicek ulang 2026-12-13: `list_repos` masih "no GitHub account linked"). Pengguna sudah diberi panduan dua jalur (sambungkan GitHub, atau unggah ZIP + tempel workflow).
- Langkah berikutnya: (1) bila GitHub tersambung → `add_repo` akses push, dorong `main`, tunggu CI hijau, baca log, perbaiki; (2) lalu gabungkan `fase-2` dan dorong; (3) lanjut Fase 3.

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
- Target iOS 16.0 (sesuai spesifikasi; iPhone pengguna iOS 26+ jelas kompatibel). Dibuat dengan SDK Xcode terbaru di runner.
- Swift 5 (SWIFT_VERSION 5.0), SwiftUI, tanpa pustaka pihak ketiga. UIKit hanya untuk kanvas (zoom/gestur) dan pembungkus sistem (kamera, share sheet).
- Bundle ID `app.fotoku.editor`. Hanya iPhone, potret dan lanskap.
- Proyek dibuat oleh XcodeGen (`project.yml`); `FotoKu.xcodeproj` dan `Config/FotoKu-Info.plist` dihasilkan saat build dan tidak di-commit.
- CI: GitHub Actions, runner `macos-26` (arm64; Xcode default 26.6; XcodeGen lewat Homebrew). Action: `actions/checkout@v7`, `actions/upload-artifact@v7` (dicek 2026-12-11 lewat tag di GitHub).
- Release: workflow memperbarui Release `latest` (pra-rilis) di tiap push ke `main`, dan membuat Release versi untuk tag `v*` atau lewat input `release_tag`.
- Data: `EditState` (daftar `EditStep` + objek/coretan yang masih "mengambang"); koordinat dinormalisasi 0–1; semua properti baru wajib Optional supaya berkas proyek lama tetap terbaca.
- Pratinjau dirender dari thumbnail ImageIO ≤2048 px; ekspor memakai foto asli resolusi penuh di thread latar. Hasil render usang dibuang (token "yang terbaru menang").
- Tidak memakai `@MainActor` pada kelas sendiri (menghindari error konkurensi Swift); pindah ke main lewat `DispatchQueue.main`.
- Suhu/tint dihitung dengan penguatan kanal (`CIColorMatrix`) supaya arahnya pasti (suhu + = lebih hangat, tint + = lebih magenta); diuji unit.
- Teks UI: kunci = teks Indonesia lewat `L("...")`; terjemahan Inggris di `Tools/strings_en.json`; `python3 Tools/build_strings.py` membuat `Resources/Localizable.xcstrings`.
- Mode contoh untuk tangkapan layar CI: argumen peluncuran `-FKDemo` (dan `-FKDemoOpen`); tidak aktif saat pemakaian biasa.
- Ikon: sementara dibuat dengan Pillow (orisinal); diganti generator Core Graphics di Fase 5.
- Instal: Windows + Sideloadly + Apple ID gratis (kedaluwarsa tiap 7 hari).

## Fase
- [x] Langkah 0 — cek lingkungan dan tanya pengguna
- [ ] Fase 1 — kerangka hijau (kode siap; menunggu GitHub untuk build CI)
- [ ] Fase 2 — inti editor (kode ditulis di cabang `fase-2`; menunggu Fase 1 hijau)
- [ ] Fase 3 — alat Tahap 1
- [ ] Fase 4 — alat Tahap 2
- [ ] Fase 5 — poles dan uji
- [ ] Fase 6 — rilis, README.md, INSTALL.md

## Masalah terbuka
1. GitHub belum tersambung (lihat Posisi sekarang).
2. Belum diketahui apakah aplikasi GitHub Claude boleh mendorong file `.github/workflows/*` (butuh izin `workflows`). Bila ditolak, pengguna menempel file workflow lewat situs GitHub (Add file > Create new file).
3. Belum diketahui apakah log CI bisa dibaca dari sesi (`gh run view --log-failed`). Bila tidak, minta pengguna menempel log gagal.
4. Kode Fase 1 dan 2 belum pernah dikompilasi; harapkan beberapa putaran perbaikan CI.

## Tautan run CI
(belum ada)

## Catatan lingkungan kerja Claude
- Tidak ada Mac, Xcode, atau Swift di lingkungan Claude; kode tidak bisa dikompilasi lokal. Semua kompilasi lewat GitHub Actions.
- Proxy GitHub sesi hanya melayani repo yang di-attach; push tag ditolak (tag dan Release dibuat oleh workflow atau lewat API).
- APK yang dilampirkan pengguna **tidak dibuka, tidak disalin, tidak dimasukkan ke repo** (aturan clean-room, bagian 3 prompt).
- Jawaban pengguna belum ada sejak panduan sambung GitHub dikirim (prompt dikirim ulang 2026-12-12 dan 2026-12-13 tanpa isi baru); sesuai aturan, pekerjaan lanjut dengan asumsi dan dicatat di sini.
