# PROGRESS — FotoKu (editor foto ala PicSay Pro untuk iPhone)

Terakhir diperbarui: 2026-12-23 12:10 (WIB)

## Posisi sekarang
- **Fase 1 — kerangka hijau**: kode, workflow, dan paket ZIP siap (cabang `main`, commit `22b3f18`), tetapi **belum pernah dibangun di CI** karena GitHub belum tersambung ke sesi Claude.
- **Fase 2 — inti editor**: ditulis lengkap di cabang lokal `fase-2` (commit `d797171`): model non-destruktif, riwayat Undo/Redo, mesin render Core Image, proyek tersimpan, beranda "Proyek Saya", kanvas zoom/geser, ekspor, tes unit, job simulator.
- **Fase 3 — alat Tahap 1**: ditulis di cabang lokal `fase-3` (belum dikompilasi, belum di-push):
  - 3a–3c (commit `be2a652`): 41 efek instan (favorit + terakhir dipakai), distorsi, potong + luruskan.
  - 3d (draf, commit berikutnya): teks (font, ukuran, jarak baris, rata, isi, garis tepi, bayangan, opasitas, frasa siap pakai, tanda tangan, stempel tanggal/jam), balon kata (4 gaya, bulat/persegi, ekor yang digeser di kanvas), 68 stiker vektor orisinal dalam 9 kategori + 72 emoji, objek dengan gestur (geser, cubit, putar, tuas pojok, ke depan/belakang, gandakan, hapus, terapkan ke gambar), kuas warna/abu-abu/penghapus (ukuran, kekerasan, opasitas, tekanan), panel "Ubah" (putar bebas, ubah ukuran lebar×tinggi, perluas tepi), putar 90°/180°, cermin, riwayat, reset.
  - Terjemahan: 330 kunci, semuanya punya padanan Inggris (`python3 Tools/build_strings.py --check`).
  - Tes unit baru: CropMath, stiker (≥60, ≥6 kategori, id unik, semua tergambar), renderer teks/balon/objek, kuas, penempelan item mengambang.
- **Panduan install**: `INSTALL.md` sudah ditulis (2026-12-22) setelah dicek ke situs resmi Sideloadly, AltStore, SideStore, dan Apple (Mode Pengembang). Tautan repo/Release di dalamnya masih umum karena nama akun GitHub belum diketahui; diisi saat Fase 6.
- Aturan: Fase 2 dan 3 **tidak di-push** sebelum Fase 1 hijau di CI (prompt: "Jangan lanjut sebelum CI hijau").
- **Penghalang tunggal**: GitHub belum tersambung ke sesi. `list_repos` selalu menjawab "no GitHub account linked" (dicek 2026-12-11, 12-12, 12-13, 12-14, 12-15, 12-16, 12-18, 12-19, 12-20, 12-21, 12-22, 12-23). Panduan klik-demi-klik sudah dikirim berulang kali (terakhir 2026-12-20). Pengguna mengirim ulang prompt yang sama (12-12 s.d. 12-23, ≥12 kali) tanpa isi baru dan belum pernah memastikan akun/repo/koneksi dibuat.
- Langkah berikutnya: (1) bila GitHub tersambung → `add_repo` (FotoKu, akses push), dorong `main`, tunggu CI hijau, baca log, perbaiki; (2) gabungkan `fase-2`, lalu `fase-3` per kelompok fitur; (3) Fase 4 (mask, cutout, retouch, transformasi/warna lanjut, data foto, font kustom, pengaturan), Fase 5, Fase 6.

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
- Swift 5 (SWIFT_VERSION 5.0), SwiftUI, tanpa pustaka pihak ketiga. UIKit hanya untuk kanvas (zoom, lapisan objek, input kuas) dan pembungkus sistem (kamera, share sheet).
- Bundle ID `app.fotoku.editor`. Hanya iPhone, potret dan lanskap.
- Proyek dibuat oleh XcodeGen (`project.yml`); `FotoKu.xcodeproj` dan `Config/FotoKu-Info.plist` dihasilkan saat build dan tidak di-commit.
- CI: GitHub Actions, runner `macos-26` (arm64; Xcode default 26.6; XcodeGen lewat Homebrew). Action: `actions/checkout@v7`, `actions/upload-artifact@v7` (dicek 2026-12-11).
- Release: workflow memperbarui Release `latest` (pra-rilis) di tiap push ke `main`, dan membuat Release versi untuk tag `v*` atau lewat input `release_tag`.
- Data: `EditState` (daftar `EditStep` + objek/coretan yang masih "mengambang"); koordinat dinormalisasi 0–1; properti baru wajib Optional supaya berkas proyek lama tetap terbaca.
- **Item mengambang**: teks/balon/stiker (`liveObjects`) dan coretan kuas (`livePaint`) melayang di atas gambar sampai "ditempel". Langkah geometri (potong, putar, cermin, ubah ukuran, perluas tepi) otomatis menempelkan item mengambang dalam entri riwayat yang sama. Efek warna/distorsi tidak menempel. Pratinjau menggambar `livePaint` di mesin render, sedangkan `liveObjects` ditampilkan sebagai lapisan UIKit di atas kanvas (ikut zoom) dan baru digambar ke citra saat ekspor.
- Bitmap objek: pusat bitmap = pusat objek; ukuran diturunkan dari lebar kanvas sehingga pratinjau = ekspor.
- Pratinjau dirender dari thumbnail ImageIO ≤2048 px; ekspor memakai foto asli resolusi penuh di thread latar. Hasil render usang dibuang (token "yang terbaru menang").
- Tidak memakai `@MainActor` pada kelas sendiri; pindah ke main lewat `DispatchQueue.main`.
- Suhu/tint dihitung dengan penguatan kanal (`CIColorMatrix`) supaya arahnya pasti; diuji unit.
- Teks UI: kunci = teks Indonesia lewat `L("...")`; terjemahan Inggris di `Tools/strings_en.json`; `python3 Tools/build_strings.py` membuat `Resources/Localizable.xcstrings`.
- Mode contoh untuk tangkapan layar CI: argumen peluncuran `-FKDemo` (dan `-FKDemoOpen`); tidak aktif saat pemakaian biasa.
- Ikon: sementara dibuat dengan Pillow (orisinal); diganti generator Core Graphics di Fase 5.
- Instal: Windows + Sideloadly + Apple ID gratis (kedaluwarsa tiap 7 hari).

## Fase
- [x] Langkah 0 — cek lingkungan dan tanya pengguna
- [ ] Fase 1 — kerangka hijau (kode siap; menunggu GitHub untuk build CI)
- [ ] Fase 2 — inti editor (kode ditulis di cabang `fase-2`; menunggu Fase 1 hijau)
- [ ] Fase 3 — alat Tahap 1 (kode ditulis di cabang `fase-3`; menunggu CI)
- [ ] Fase 4 — alat Tahap 2
- [ ] Fase 5 — poles dan uji
- [ ] Fase 6 — rilis, README.md, INSTALL.md

## Pemeriksaan tanpa kompiler (karena CI belum bisa dipakai)
- `Tools/check_swift.py` (di luar repo; keseimbangan kurung, tipe ganda, kunci `L()` tanpa terjemahan): 57 berkas Swift, 0 masalah (2026-12-22).
- `python3 Tools/build_strings.py --check`: 330 kunci, 0 tanpa terjemahan.
- Ulasan subagen independen (membaca kode seperti kompiler): Fase 1–2 selesai (1 LIKELY dan 3 UNSURE; sebagian diperbaiki). Ulasan berkas Fase 3 oleh subagen gagal tiga putaran (2026-12-20, 12-21, 12-22) karena batas pemakaian 5 jam akun gratis; tidak ada temuan yang berhasil dilaporkan. Pengganti: pemeriksaan ulang sendiri pada titik paling berisiko.
- **Pemeriksaan ulang sendiri (2026-12-23)**: dibaca baris demi baris seperti kompiler: ObjectEditorView, PanelComponents, ObjectOverlay, CanvasView, PaintInput, EditorView, ObjectsPanel, BrushPanel, TransformPanel, EditorViewModel, ObjectRenderer, TextRenderer, BubbleRenderer, PaintRenderer, RenderEngine, Exporter. Hasil: tidak ada kesalahan kompilasi yang terlihat; dua perbaikan kecil (tombol "Selesai" untuk papan angka di panel Ubah Ukuran; salinan `let` sebelum thread latar di `saveNow`). Skrip tambahan `check_pen_calls.py` (di luar repo) memeriksa 494 panggilan StickerPen/StickerPath (nama dan jumlah argumen): 0 masalah; 68 stiker, 68 fungsi gambar, semua nama punya terjemahan Inggris. Belum diperiksa baris demi baris: StickerDrawingsA/B/C isi gambar, Tests Fase 3. Semua ini tetap tanpa kompiler; CI nanti yang menentukan.

## Masalah terbuka
1. GitHub belum tersambung (lihat Posisi sekarang).
2. Belum diketahui apakah aplikasi GitHub Claude boleh mendorong `.github/workflows/*` (butuh izin `workflows`). Bila ditolak, pengguna menempel file workflow lewat situs GitHub (Add file > Create new file).
3. Belum diketahui apakah log CI bisa dibaca dari sesi (`gh run view --log-failed`). Bila tidak, minta pengguna menempel ±50 baris log gagal.
4. Seluruh kode (Fase 1–3) belum pernah dikompilasi; harapkan beberapa putaran perbaikan CI.
5. Belum diuji di iPhone sungguhan: semua gestur, kuas dengan tekanan, performa foto 12 MP.

## Tautan run CI
(belum ada)

## Catatan lingkungan kerja Claude
- Tidak ada Mac, Xcode, atau Swift di lingkungan Claude; kode tidak bisa dikompilasi lokal. Semua kompilasi lewat GitHub Actions.
- Proxy GitHub sesi hanya melayani repo yang di-attach; push tag ditolak (tag dan Release dibuat oleh workflow atau lewat API).
- APK yang dilampirkan pengguna **tidak dibuka, tidak disalin, tidak dimasukkan ke repo** (aturan clean-room, bagian 3 prompt).
- Pengguna belum menjawab sejak panduan sambung GitHub dikirim; sesuai aturan, pekerjaan lanjut dengan asumsi dan dicatat di sini.
