# PROGRESS — FotoKu (editor foto ala PicSay Pro untuk iPhone)

Terakhir diperbarui: 2027-01-01 (WIB)

## Posisi sekarang
- **GitHub tersambung** sejak 2026-12-23 21:29 WIB (pengguna menjawab "sudah"). Repo publik: https://github.com/ragtxx/FotoKu (akun `ragtxx`). Remote lokal `origin` = `https://github.com/ragtxx/fotoku` (nama huruf kecil, dialihkan GitHub).
- **Fase 1 — HIJAU** (2026-12-24): run https://github.com/ragtxx/FotoKu/actions/runs/51481980054. IPA lolos validasi (ID `app.fotoku.editor`, versi 0.1.0, MinimumOSVersion 16.0, biner arm64). Rilis pra-rilis `latest`: https://github.com/ragtxx/FotoKu/releases/tag/latest (FotoKu.ipa, 313 KB).
- **Fase 2 — HIJAU** (cabang `fase-2`): run https://github.com/ragtxx/FotoKu/actions/runs/51483462303. Build IPA sukses; tes unit di simulator: 35 tes, 0 gagal; artifact tangkapan layar ada (belum bisa saya lihat sendiri: unduhan artifact diblokir proxy sesi).
- **Fase 3 — HIJAU** (cabang `fase-3`, lalu digabung ke `main`): run https://github.com/ragtxx/FotoKu/actions/runs/51486336861 (IPA sukses, **81 tes unit, 0 gagal**, kompilasi pertama semua kode Fase 3 langsung lolos). Isi: efek 41, distorsi, potong/luruskan, teks, balon, 68 stiker + emoji, objek dengan gestur, kuas, ubah ukuran/putar bebas/perluas tepi, riwayat, ekspor. Run `main` setelah penggabungan: https://github.com/ragtxx/FotoKu/actions/runs/51489102833 (IPA + simulator keduanya hijau). Rilis `latest` = "Build terbaru (nomor 7)", FotoKu.ipa ±1 MB.
- **Masalah CI yang sudah dipecahkan**: runner arm64 `macos-26` dibatalkan GitHub karena kapasitas ("The job was not acquired by Runner of type hosted", 2 kali, masing-masing 15 menit). Pindah ke `macos-26-intel` (label resmi, gratis untuk repo publik). Di runner Intel `brew install xcodegen` dikompilasi dari sumber (>25 menit), jadi XcodeGen diunduh dari rilis resmi lewat `Tools/install_xcodegen.sh` (Homebrew hanya cadangan).
- **Panduan install**: `INSTALL.md` ditulis 2026-12-22 setelah dicek ke situs resmi; tautan repo/Release nyata sudah diisi (2026-12-24); dicek ulang lagi di Fase 6.
- **Fase 4a — HIJAU** (seleksi/mask untuk warna, efek, distorsi): run cabang https://github.com/ragtxx/FotoKu/actions/runs/51536254841 (101 tes, 0 gagal) dan run `main` https://github.com/ragtxx/FotoKu/actions/runs/51538061345.
- **Fase 4b — HIJAU** (potong latar: subjek otomatis Vision, tongkat ajaib, hapus latar, warna latar, simpan ke album Cutouts): run pertama https://github.com/ragtxx/FotoKu/actions/runs/51996265482 gagal pada 2 pernyataan tes (`MaskCodec.resized` berbasis Quartz menghasilkan mask putih penuh untuk sumber 2×2; diganti bilinear buatan sendiri), run perbaikan https://github.com/ragtxx/FotoKu/actions/runs/51998730600 hijau (**127 tes, 0 gagal**; IPA 3m12s, simulator 21m49s). Hasil gabung ke `main`: https://github.com/ragtxx/FotoKu/actions/runs/52038452574 **hijau** (18m30s), Release `latest` diperbarui.
- **Fase 4c — HIJAU** (foto sisipan + mode campur + album Cutouts): run cabang https://github.com/ragtxx/FotoKu/actions/runs/52370643627 (**158 tes, 0 gagal**; IPA dan simulator lolos) dan run `main` https://github.com/ragtxx/FotoKu/actions/runs/52374896148 **hijau**, Release `latest` diperbarui.
- **Fase 4d — HIJAU** (alat Retus: klon, kuas riwayat, warp, mata merah): run pertama https://github.com/ragtxx/FotoKu/actions/runs/52598339130 gagal pada 1 tes (`testWarpIsLimitedBySelection`: kesalahan di tes, bukan di kode; garis seleksi berdiameter 1,0 pada foto 200×100 ternyata mencakup seluruh tinggi foto), 197 dari 198 tes lolos dan IPA sukses sejak push pertama; run perbaikan https://github.com/ragtxx/FotoKu/actions/runs/52601577884 **hijau** (**198 tes, 0 gagal**; IPA 1,2 MB, ID/versi/arm64 tervalidasi; IPA 4m20s, simulator 14m11s). Hasil gabung ke `main`: https://github.com/ragtxx/FotoKu/actions/runs/52605104576 **hijau** (IPA dan simulator lolos; Release `latest` diperbarui 2026-12-29 20:19 UTC, FotoKu.ipa 1,27 MB).
- **Fase 4e — HIJAU** (transformasi lanjut: perspektif dengan potong otomatis, regang, skala dan putar): kompilasi dan semua tes lolos pada push pertama. Run cabang https://github.com/ragtxx/FotoKu/actions/runs/52664194311 (**225 tes, 0 gagal**, 27 tes baru; IPA dan simulator lolos) dan run `main` https://github.com/ragtxx/FotoKu/actions/runs/52666300360 **hijau**; Release `latest` diperbarui 2026-12-30 02:56 UTC (FotoKu.ipa 1,29 MB).
- Langkah berikutnya: warna lanjut (4f) → data foto → font kustom → pengaturan (satu push per kelompok) → Fase 5 → Fase 6.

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
- **Seleksi (4a)**: `SelectionSpec` (mask dasar opsional + coretan tambah/hapus + balik + haluskan tepi) disalin ke langkah warna/efek/distorsi saat dikomit; `RenderEngine` memadukan hasil dan gambar asli lewat `CIBlendWithMask` (putih = diproses). Langkah geometri menempelkan item mengambang dan mengosongkan seleksi; `.cutout` memakai lalu mengosongkan seleksi. Mask disimpan sebagai PNG abu-abu RGB di `assets/` proyek (`mask-<uuid>.png`).
- **Potong latar (4b)**: `StepKind.cutout` (mask → alfa) dan `.background` (warna di belakang). `MaskCodec` (CPU) untuk bilinear/union/invers/batas; `SubjectMasker` (Vision) dan `MagicWand` (isi banjir) menghasilkan mask; `CutoutStore` menyimpan hasil potong ke `Documents/Cutouts` (PNG + thumbnail 256 px).
- **Foto sisipan (4c)**: `ObjectType.image` + `ImageSpec` (nama berkas aset, rasio, mode campur, lebar sebagai pecahan kanvas). Berkas disalin ke `assets/` proyek (maks 2048 px; PNG bila ada transparansi, JPEG bila tidak; orientasi EXIF sudah diterapkan). `ObjectRenderer.composite(_:over:assets:)` memakai Core Image: Normal = over; Kalikan = `CIMultiplyBlendMode`; Tambah = `CILinearDodgeBlendMode` di ruang sRGB (dibungkus `CILinearToSRGBToneCurve`/`CISRGBToneCurveToLinear`); Ganti = `CISourceOutCompositing` pada persegi foto lalu foto ditumpuk (bagian transparan melubangi), opasitas < 1 memakai `CIDissolveTransition`. Pratinjau di layar memakai `layer.compositingFilter` (`multiplyBlendMode`/`plusL`, dicoba terbaik) sehingga bisa sedikit berbeda dari hasil akhir; mode Ganti belum punya pratinjau khusus (tampil seperti Normal). Nama tombol Multiply di UI: "Kalikan" (karena "Gandakan" sudah berarti duplikat objek).
- **Retus (4d)**: empat langkah baru dengan muatan `RetouchSpec`: `.clone`, `.historyPaint`, `.warp`, `.redEye` (semuanya boleh dibatasi seleksi). Setiap coretan atau ketukan = satu langkah = satu tahap riwayat. *Klon*: mask dari coretan (`RetouchPipeline.strokeMask`, diperkecil maks 2048 px, kekuatan = pengali abu-abu), sumber = citra sebelum langkah digeser sejauh `offsetX/Y` (pecahan lebar/tinggi, y ke bawah), digabung dengan `CIBlendWithMask`; jarak sumber-tujuan ditetapkan pada coretan pertama setelah titik sumber diketuk lalu dipakai terus (mode "sejajar"). *Kuas riwayat*: sumber = hasil setelah k langkah pertama (`sourceStepCount`, 0 = foto asli); `RenderEngine.render` menyimpan hanya potret yang dibutuhkan dan sumber hanya sah bila tidak ada langkah geometri antara k dan langkah itu (`RetouchPipeline.historySourceIsValid`), kalau tidak langkah itu tidak berefek. *Warp*: **dihitung di CPU, bukan `CIDisplacementDistortion`**, karena filter itu menggeser piksel menurut selisih nilai abu-abu tetangga (turunan peta tinggi) sehingga tidak bisa menyatakan vektor dorong bebas. `WarpEngine` membuat medan pergeseran pada grid kasar (maks 256 simpul), cap kuas tiap jari-jari/6 di sepanjang jalur dengan pembobotan (1-t²)², pergeseran cap digabung tepat dengan medan lama (F' = D + F(q-D)) sehingga piksel yang sudah bergeser ikut terbawa; mode dorong/kembang/kempis; lalu hanya kotak yang terkena dibaca (`PixelPatch.read`), dipetakan ulang bilinear, dan ditimpakan kembali (`PixelPatch.replacing`), jadi sisa foto tidak tersentuh dan foto 12 MP tidak perlu dibaca utuh. Hasil warp diingat (`StepResultCache`, maks 4 entri, hanya gambar ≤ 4,2 juta piksel) selama foto dasar dan semua langkah sebelumnya sama. Rumus diuji dulu di prototipe Python (pergeseran blok 20 px yang didorong 20 px: sekitar 15 px). *Mata merah*: tambalan kecil di sekitar titik; piksel pekat yang merahnya jauh di atas rata-rata hijau dan biru (rasio > 1,7, penuh di 2,4) diturunkan ke 85% rata-rata hijau-biru, memudar ke tepi lingkaran; kulit (rasio sekitar 1,4) tidak berubah. Keterbatasan yang diketahui: warp belum punya pratinjau langsung saat jari menyeret (hasilnya muncul begitu jari diangkat); dorongan sangat kuat memampatkan detail tipis di tepi depan (sampel bilinear tanpa penyaring); belum diuji di iPhone sungguhan.
- **Transformasi lanjut (4e)**: dua langkah geometri baru, `.perspective` (`PerspectiveParams`: `vertical`, `horizontal` -1...1, `autoCrop`) dan `.scaleRotate` (`ScaleRotateParams`: `scale`, `stretchX/Y`, `angle`, `offsetX/Y`); keduanya `isGeometric` (objek dan coretan mengambang ditempel dulu, seleksi dikosongkan, sumber kuas riwayat yang melewatinya tidak sah) dan bukan `isMaskable`. *Perspektif*: `CIPerspectiveTransform`; sudut hanya bergeser ke dalam (maks 30% lebar atau tinggi pada nilai 1), positif = sisi atas/kiri menyempit, negatif = sisi bawah/kanan; tanpa `autoCrop` bingkai tetap dan sudut kosong transparan, dengan `autoCrop` hasil dipotong ke persegi panjang sejajar sumbu terbesar di dalam segi empat baru yang berperbandingan sama dengan foto (pencarian biner pada skala, tiap skala memindai 33×33 posisi pusat dan memilih yang terdekat ke tengah, sisa 1,5 piksel agar tepi lembut tidak ikut). *Skala dan putar / Regang*: satu transformasi affine di dalam bingkai yang sama (regang dan skala pada sumbu foto, lalu putar di sekitar pusat, lalu geser); bagian yang tidak tertutup transparan (papan catur di kanvas, bisa diisi lewat "Warna latar"), bagian yang keluar bingkai terpotong. Panel "Ubah" mendapat tiga tab baru (Perspektif, Regang, Skala dan putar); slider faktor memakai skala logaritmik dan menempel ke 1,00×. Perbaikan terkait: `fullResolutionSize` (dipakai tab "Ubah ukuran") kini dihitung dari render terakhir TANPA pratinjau sementara (`committedPreviewSize`), jadi pratinjau putar bebas atau perspektif yang belum diterapkan tidak lagi merusak angka lebar/tinggi awal. Belum diuji di iPhone sungguhan; handel sudut yang bisa diseret langsung di kanvas belum ada (hanya slider).
- **Warna lanjut (4f)**: empat langkah baru: `.curves` (`CurvesParams`: kurva utama + merah/hijau/biru, titik kontrol terurut), `.rgbAdjust` (`RGBAdjustParams`, penguat 0,4×...1,6× per saluran lewat `CIColorMatrix`), `.toneColor` (`ToneColorParams`: warna + jumlah untuk sorotan dan untuk midtone) dan `.frame` (`FrameParams`: ketebalan, radius sudut, warna). Tiga langkah warna boleh dibatasi seleksi; `.frame` tidak (dan bukan langkah geometri: piksel tidak bergeser, ukuran foto tetap). *Kurva*: titik dirapikan (`ColorPipeline.normalizedPoints`), dihitung jadi tabel 256 entri dengan interpolasi kubik monoton Fritsch-Carlson (tidak pernah melewati titik kontrolnya), kurva utama dipakai dulu lalu kurva saluran, lalu `CIColorCurves` (ruang sRGB). Rumus tabel diverifikasi dulu dengan salinan Python. Editor kurva (`CurveEditorView`): lima titik, titik ujung hanya naik-turun, titik dalam tidak boleh melewati tetangga; hitungan geometrinya di `CurveEditorMath` (diuji); tombol bentuk siap pakai (Lurus, Kontras, Terang, Gelap, Pudar) sebagai alternatif menyeret (juga untuk VoiceOver). *Nada warna*: bobot sorotan = clamp(2L-1) dan bobot midtone = segitiga 1-|2L-1| dari kecerahan sRGB, dicampur lewat `CIBlendWithMask` dengan hasil `CIColorBlendMode` (hue dan saturasi dari warna pilihan, terang-gelap milik foto), bentuk transparan dijaga `CISourceInCompositing`. *Bingkai polos dan sudut membulat*: `CIRoundedRectangleGenerator` (cadangan: digambar dengan Core Graphics); cincin warna = bentuk luar berwarna, foto dipotong oleh bentuk dalam (radius dalam = radius luar - tebal) sehingga lebar cincin rata; tanpa ketebalan hanya sudut yang menjadi transparan (simpan PNG agar tetap transparan; JPEG meratakan ke putih). UI: tombol baru "Kurva" di bilah bawah (tab Kurva, RGB, Nada warna) dan tab "Bingkai polos" di panel Ubah. Belum diuji di iPhone sungguhan; rasa seret titik kurva di layar sentuh belum dicoba.
- Pemicu CI: dorongan yang hanya mengubah `*.md` atau `docs/**` tidak lagi menjalankan build (`paths-ignore`); tag `v*` selalu membangun.

## Fase
- [x] Langkah 0 — cek lingkungan dan tanya pengguna
- [x] Fase 1 — kerangka hijau (run 51481980054; IPA tervalidasi)
- [x] Fase 2 — inti editor (run 51483462303; 35 tes unit lolos)
- [x] Fase 3 — alat Tahap 1 (run 51486336861; 81 tes unit lolos)
- [ ] Fase 4 — alat Tahap 2 (sedang dikerjakan)
  - [x] 4a seleksi/mask (run 51536254841; 101 tes)
  - [x] 4b potong latar + album Cutouts (run 51998730600; 127 tes)
  - [x] 4c objek gambar + mode campur (Normal/Kalikan/Tambah/Ganti) + penjelajah Cutouts (run 52370643627; 158 tes)
  - [x] 4d retouch: warp (dorong/kembang/kempis, dihitung di CPU), klon, kuas riwayat, mata merah (run 52601577884; 198 tes)
  - [x] 4e transformasi lanjut (perspektif, regang, skala+putar) (run 52664194311; 225 tes)
  - [ ] 4f warna lanjut (kurva, RGB, warna sorotan/tengah, bingkai polos, sudut membulat)
  - [ ] 4g data foto (lokasi di peta, hapus geotag EXIF)
  - [ ] 4h font kustom (.ttf/.otf dari Files)
  - [ ] 4i pengaturan (format ekspor, ukuran impor, sembunyikan status bar, pan multi-sentuh, teks tanda tangan)
- [ ] Fase 5 — poles dan uji
- [ ] Fase 6 — rilis, README.md, INSTALL.md

## Pemeriksaan tanpa kompiler (dilakukan sebelum CI tersedia)
- `Tools/check_swift.py` (di luar repo; keseimbangan kurung, tipe ganda, kunci `L()` tanpa terjemahan): 57 berkas Swift, 0 masalah (2026-12-22).
- `python3 Tools/build_strings.py --check`: 360 kunci, 0 tanpa terjemahan (setelah 4b).
- Ulasan subagen independen (membaca kode seperti kompiler): Fase 1–2 selesai (1 LIKELY dan 3 UNSURE; sebagian diperbaiki). Ulasan berkas Fase 3 oleh subagen gagal tiga putaran (2026-12-20, 12-21, 12-22) karena batas pemakaian 5 jam akun gratis; tidak ada temuan yang berhasil dilaporkan. Pengganti: pemeriksaan ulang sendiri pada titik paling berisiko.
- **Pemeriksaan ulang sendiri (2026-12-23)**: dibaca baris demi baris seperti kompiler: ObjectEditorView, PanelComponents, ObjectOverlay, CanvasView, PaintInput, EditorView, ObjectsPanel, BrushPanel, TransformPanel, EditorViewModel, ObjectRenderer, TextRenderer, BubbleRenderer, PaintRenderer, RenderEngine, Exporter. Hasil: tidak ada kesalahan kompilasi yang terlihat; dua perbaikan kecil (tombol "Selesai" untuk papan angka di panel Ubah Ukuran; salinan `let` sebelum thread latar di `saveNow`). Skrip tambahan `check_pen_calls.py` (di luar repo) memeriksa 494 panggilan StickerPen/StickerPath (nama dan jumlah argumen): 0 masalah; 68 stiker, 68 fungsi gambar, semua nama punya terjemahan Inggris. Belum diperiksa baris demi baris: StickerDrawingsA/B/C isi gambar, Tests Fase 3. Semua ini tetap tanpa kompiler; CI nanti yang menentukan.

## Masalah terbuka
1. Runner arm64 GitHub kekurangan kapasitas (kabar resmi: tambahan kapasitas Mac direncanakan Januari 2027). Selama itu pakai `macos-26-intel`; label bisa diganti lewat input `runner` pada Run workflow. Runner Intel akan dipensiunkan GitHub pada 2027, perlu dicek ulang di Fase 6.
2. Simulator iOS di runner Intel: tes unit lolos (Fase 2); tangkapan layar belum pernah saya lihat langsung.
3. Belum diuji di iPhone sungguhan: semua gestur, kuas dengan tekanan, performa foto 12 MP, pemasangan lewat Sideloadly. Khusus 4a/4b: pemisahan subjek Vision (`VNGenerateForegroundInstanceMaskRequest`, iOS 17+; cadangan `VNGeneratePersonSegmentationRequest`) hanya terbukti lolos kompilasi, tidak dijalankan di tes; kenyamanan tongkat ajaib dan kuas seleksi belum dirasakan di layar sentuh asli.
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
| 4a (fase-4) | https://github.com/ragtxx/FotoKu/actions/runs/51536254841 | **hijau**, 101 tes lolos |
| 4a (main, hasil gabung) | https://github.com/ragtxx/FotoKu/actions/runs/51538061345 | **hijau** |
| 4b (fase-4) | https://github.com/ragtxx/FotoKu/actions/runs/51996265482 | gagal: 2 pernyataan di `testResizeKeepsCornerValues` (resize Quartz) |
| 4b (fase-4, perbaikan) | https://github.com/ragtxx/FotoKu/actions/runs/51998730600 | **hijau**, 127 tes lolos (IPA 3m12s; simulator 21m49s) |
| 4b (main, hasil gabung) | https://github.com/ragtxx/FotoKu/actions/runs/52038452574 | **hijau** (18m30s) |
| 4c (fase-4) | https://github.com/ragtxx/FotoKu/actions/runs/52370643627 | **hijau**, 158 tes lolos |
| 4c (main, hasil gabung) | https://github.com/ragtxx/FotoKu/actions/runs/52374896148 | **hijau** |
| 4d (fase-4) | https://github.com/ragtxx/FotoKu/actions/runs/52598339130 | gagal: 1 tes (`testWarpIsLimitedBySelection`, kesalahan tes); 197/198 tes lolos, IPA sukses |
| 4d (fase-4, perbaikan) | https://github.com/ragtxx/FotoKu/actions/runs/52601577884 | **hijau**, 198 tes lolos |
| 4d (main, hasil gabung) | https://github.com/ragtxx/FotoKu/actions/runs/52605104576 | **hijau** |
| 4e (fase-4) | https://github.com/ragtxx/FotoKu/actions/runs/52664194311 | **hijau**, 225 tes lolos |
| 4e (main, hasil gabung) | https://github.com/ragtxx/FotoKu/actions/runs/52666300360 | **hijau** |

## Catatan lingkungan kerja Claude
- Tidak ada Mac, Xcode, atau Swift di lingkungan Claude; kode tidak bisa dikompilasi lokal. Semua kompilasi lewat GitHub Actions; log dibaca dengan `gh run view <id> --log` (GraphQL diblokir: `gh release list/view` tidak jalan, pakai `gh api repos/ragtxx/FotoKu/...`).
- Proxy GitHub sesi hanya melayani repo yang di-attach; push tag ditolak (tag dan Release dibuat oleh workflow atau lewat API).
- APK yang dilampirkan pengguna **tidak dibuka, tidak disalin, tidak dimasukkan ke repo** (aturan clean-room, bagian 3 prompt).
- Pengguna sering mengirim ulang prompt yang sama (pemicu otomatis "balas nanti"); pekerjaan lanjut dengan asumsi dan dicatat di sini.

