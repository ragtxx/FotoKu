# PROGRESS — FotoKu (editor foto ala PicSay Pro untuk iPhone)

Terakhir diperbarui: 2026-12-24 14:30 (WIB)

## Posisi sekarang
- **GitHub tersambung** sejak 2026-12-23 21:29 WIB (pengguna menjawab "sudah"). Repo publik: https://github.com/ragtxx/FotoKu (akun `ragtxx`). Remote lokal `origin` = `https://github.com/ragtxx/fotoku` (nama huruf kecil, dialihkan GitHub).
- **Fase 1 — HIJAU** (2026-12-24): run https://github.com/ragtxx/FotoKu/actions/runs/51481980054. IPA lolos validasi (ID `app.fotoku.editor`, versi 0.1.0, MinimumOSVersion 16.0, biner arm64). Rilis pra-rilis `latest`: https://github.com/ragtxx/FotoKu/releases/tag/latest (FotoKu.ipa, 313 KB).
- **Fase 2 — HIJAU** (cabang `fase-2`): run https://github.com/ragtxx/FotoKu/actions/runs/51483462303. Build IPA sukses; tes unit di simulator: 35 tes, 0 gagal; artifact tangkapan layar ada (belum bisa saya lihat sendiri: unduhan artifact diblokir proxy sesi).
- **Fase 3 — HIJAU** (cabang `fase-3`, lalu digabung ke `main`): run https://github.com/ragtxx/FotoKu/actions/runs/51486336861 (IPA sukses, **81 tes unit, 0 gagal**, kompilasi pertama semua kode Fase 3 langsung lolos). Isi: efek 41, distorsi, potong/luruskan, teks, balon, 68 stiker + emoji, objek dengan gestur, kuas, ubah ukuran/putar bebas/perluas tepi, riwayat, ekspor. Run `main` setelah penggabungan: https://github.com/ragtxx/FotoKu/actions/runs/51489102833 (IPA + simulator keduanya hijau). Rilis `latest` = "Build terbaru (nomor 7)", FotoKu.ipa ±1 MB.
- **Masalah CI yang sudah dipecahkan**: runner arm64 `macos-26` dibatalkan GitHub karena kapasitas ("The job was not acquired by Runner of type hosted", 2 kali, masing-masing 15 menit). Pindah ke `macos-26-intel` (label resmi, gratis untuk repo publik). Di runner Intel `brew install xcodegen` dikompilasi dari sumber (>25 menit), jadi XcodeGen diunduh dari rilis resmi lewat `Tools/install_xcodegen.sh` (Homebrew hanya cadangan).
- **Panduan install**: `INSTALL.md` ditulis 2026-12-22 setelah dicek ke situs resmi; tautan repo/Release nyata sudah diisi (2026-12-24); dicek ulang lagi di Fase 6.
- Langkah berikutnya: **Fase 4** (urutan: seleksi/mask → cutout → retouch → transformasi lanjut → warna lanjut → data foto → font kustom → pengaturan; satu push per kelompok) → Fase 5 → Fase 6.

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
- CI: GitHub Actions, runner `macos-26-intel` (Xcode default 26.6; XcodeGen dari rilis resmi lewat `Tools/install_xcodegen.sh`). Action: `actions/checkout@v7`, `actions/upload-artifact@v7` (dicek 2026-12-11). Label runner dicek ke dokumentasi resmi GitHub 2026-12-24.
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
- [x] Fase 1 — kerangka hijau (run 51481980054; IPA tervalidasi)
- [x] Fase 2 — inti editor (run 51483462303; 35 tes unit lolos)
- [x] Fase 3 — alat Tahap 1 (run 51486336861; 81 tes unit lolos)
- [ ] Fase 4 — alat Tahap 2 (sedang dikerjakan: 4a seleksi/mask)
- [ ] Fase 5 — poles dan uji
- [ ] Fase 6 — rilis, README.md, INSTALL.md

## Pemeriksaan tanpa kompiler (dilakukan sebelum CI tersedia)
- `Tools/check_swift.py` (di luar repo; keseimbangan kurung, tipe ganda, kunci `L()` tanpa terjemahan): 57 berkas Swift, 0 masalah (2026-12-22).
- `python3 Tools/build_strings.py --check`: 330 kunci, 0 tanpa terjemahan.
- Ulasan subagen independen (membaca kode seperti kompiler): Fase 1–2 selesai (1 LIKELY dan 3 UNSURE; sebagian diperbaiki). Ulasan berkas Fase 3 oleh subagen gagal tiga putaran (2026-12-20, 12-21, 12-22) karena batas pemakaian 5 jam akun gratis; tidak ada temuan yang berhasil dilaporkan. Pengganti: pemeriksaan ulang sendiri pada titik paling berisiko.
- **Pemeriksaan ulang sendiri (2026-12-23)**: dibaca baris demi baris seperti kompiler: ObjectEditorView, PanelComponents, ObjectOverlay, CanvasView, PaintInput, EditorView, ObjectsPanel, BrushPanel, TransformPanel, EditorViewModel, ObjectRenderer, TextRenderer, BubbleRenderer, PaintRenderer, RenderEngine, Exporter. Hasil: tidak ada kesalahan kompilasi yang terlihat; dua perbaikan kecil (tombol "Selesai" untuk papan angka di panel Ubah Ukuran; salinan `let` sebelum thread latar di `saveNow`). Skrip tambahan `check_pen_calls.py` (di luar repo) memeriksa 494 panggilan StickerPen/StickerPath (nama dan jumlah argumen): 0 masalah; 68 stiker, 68 fungsi gambar, semua nama punya terjemahan Inggris. Belum diperiksa baris demi baris: StickerDrawingsA/B/C isi gambar, Tests Fase 3. Semua ini tetap tanpa kompiler; CI nanti yang menentukan.

## Masalah terbuka
1. Runner arm64 GitHub kekurangan kapasitas (kabar resmi: tambahan kapasitas Mac direncanakan Januari 2027). Selama itu pakai `macos-26-intel`; label bisa diganti lewat input `runner` pada Run workflow. Runner Intel akan dipensiunkan GitHub pada 2027, perlu dicek ulang di Fase 6.
2. Simulator iOS di runner Intel: tes unit lolos (Fase 2); tangkapan layar belum pernah saya lihat langsung.
3. Belum diuji di iPhone sungguhan: semua gestur, kuas dengan tekanan, performa foto 12 MP, pemasangan lewat Sideloadly.
4. (Selesai) Fase 3 langsung lolos kompilasi pada push pertama.
5. Unduhan artifact dari sesi Claude diblokir proxy (host blob.core.windows.net); pengguna melihat artifact lewat halaman run di GitHub.

## Tautan run CI
| Fase | Run | Hasil |
|---|---|---|
| 1 (main) | https://github.com/ragtxx/FotoKu/actions/runs/51356527103 | gagal: runner arm64 tidak tersedia (kapasitas), 2 percobaan |
| 1 (main) | https://github.com/ragtxx/FotoKu/actions/runs/51477992626 | dibatalkan: `brew install xcodegen` >25 menit di runner Intel |
| 1 (main) | https://github.com/ragtxx/FotoKu/actions/runs/51481980054 | **hijau**, IPA tervalidasi |
| 2 (fase-2) | https://github.com/ragtxx/FotoKu/actions/runs/51483462303 | **hijau**, 35 tes lolos |
| 3 (fase-3) | https://github.com/ragtxx/FotoKu/actions/runs/51486336861 | **hijau**, 81 tes lolos |
| 3 (main, hasil gabung) | https://github.com/ragtxx/FotoKu/actions/runs/51489102833 | **hijau** (IPA 2m30s; simulator 18m45s), Release `latest` diperbarui |

## Catatan lingkungan kerja Claude
- Tidak ada Mac, Xcode, atau Swift di lingkungan Claude; kode tidak bisa dikompilasi lokal. Semua kompilasi lewat GitHub Actions; log dibaca dengan `gh run view <id> --log` (GraphQL diblokir: `gh release list/view` tidak jalan, pakai `gh api repos/ragtxx/FotoKu/...`).
- Proxy GitHub sesi hanya melayani repo yang di-attach; push tag ditolak (tag dan Release dibuat oleh workflow atau lewat API).
- APK yang dilampirkan pengguna **tidak dibuka, tidak disalin, tidak dimasukkan ke repo** (aturan clean-room, bagian 3 prompt).
- Pengguna sering mengirim ulang prompt yang sama (pemicu otomatis "balas nanti"); pekerjaan lanjut dengan asumsi dan dicatat di sini.

