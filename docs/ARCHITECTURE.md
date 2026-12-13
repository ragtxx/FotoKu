# Arsitektur FotoKu (indeks untuk pengembang)

Aplikasi iOS 16+, Swift 5, SwiftUI + sedikit UIKit, hanya framework Apple. Proyek dibuat oleh XcodeGen dari `project.yml`.

## Peta folder
| Folder | Isi |
|---|---|
| `App/` | `FotoKuApp` (titik masuk), `RootView` (membuka `HomeView`), `DemoMode` (argumen `-FKDemo` untuk tangkapan layar CI) |
| `Core/Model/` | `EditModel` (semua parameter + `EditStep` + `EditState`), `ProjectModel` (`ProjectDocument`, `ProjectSummary`, `ImportSizeOption`), `RGBAColor` |
| `Core/History/` | `HistoryStack` (Undo/Redo/lompat/reset; menyimpan `EditState` penuh per tahap) |
| `Core/Render/` | `CIHelpers`, `AdjustPipeline`, `GeometryPipeline`, `FilterLibrary` (efek), `RenderEngine` (menjalankan langkah), `ImageLoader` (ImageIO), `Exporter` |
| `Core/Storage/` | `ProjectStore` (Documents/Projects/<uuid>/...), `ProjectStore+Assets`, `AppSettings` |
| `Features/Home/` | `HomeView`, `HomeViewModel`, `NewCanvasSheet` |
| `Features/Editor/` | `EditorView`, `EditorViewModel`, `CanvasView` (`ZoomCanvas` UIKit), `AdjustPanel`, `EditorSheets` (riwayat, ekspor), `SystemSheets` (share, berkas, kamera, simpan ke Foto) |
| `Features/{Filters,Crop,Text,Stickers,Draw}/` | Diisi di Fase 3 |
| `Resources/` | `Localizable.xcstrings` (dibuat oleh `Tools/build_strings.py`), `Assets.xcassets` |
| `Tests/` | `HistoryStackTests`, `RenderEngineTests`, `ProjectStoreTests` |
| `Tools/` | `build_strings.py`, `strings_en.json`, `pick_simulator.py` |

## Aliran data
1. Pengguna memilih foto → `HomeViewModel.handlePicked` → `ProjectStore.createFromFile` (salin/perkecil, thumbnail, `project.json`).
2. `EditorViewModel.load()` membaca `ProjectDocument`, membuat citra dasar dari thumbnail ImageIO ≤2048 px, lalu `requestRender()`.
3. Setiap perubahan = `commit(step, label:)` → `HistoryStack.push` → render ulang → simpan otomatis (0,8 dtk).
4. Pratinjau sementara (slider): `setPending(step)`; baru masuk riwayat saat `commit`.
5. Render: `RenderEngine.render(base:state:pending:assets:)` menerapkan `state.steps` berurutan lewat `applyStep`. Ekspor memakai fungsi yang sama pada foto asli resolusi penuh (`Exporter`).

## Aturan penting
- **Properti baru di model wajib Optional** (atau punya nilai awal yang tidak mengubah arti) agar `project.json` lama tetap terbaca.
- Koordinat objek/coretan dinormalisasi 0–1 (ukuran relatif lebar kanvas) supaya pratinjau dan ekspor identik.
- Operasi geometri (crop, putar, cermin, ubah ukuran, border) mengubah bingkai; objek yang masih "mengambang" harus di-bake dulu (`StepKind.bake`) — dikerjakan di Fase 3.
- CIFilter dipanggil lewat `CIImage.fk(nama, parameter)`: kunci yang tidak dikenal diabaikan, filter gagal mengembalikan gambar asli (tidak crash).
- Jangan pakai `@MainActor` pada kelas sendiri; pindah ke main lewat `DispatchQueue.main`. Panggilan API UIKit hanya dari view/representable/UIView.
- Teks UI memakai `L("teks Indonesia")`. Setelah menambah teks: tambah terjemahan di `Tools/strings_en.json`, jalankan `python3 Tools/build_strings.py`.

## Menambah efek instan
Tambah `EffectDef` di `FilterLibrary.all` (id unik, nama Indonesia, kategori, closure `make`). Tes `RenderEngineTests` otomatis memeriksa: id unik, ukuran keluaran sama, kekuatan 0 = gambar asli.

## Menambah alat penyuntingan
1. Tambah `StepKind` + muatan Optional di `EditStep` (+ pabrik statis).
2. Tangani di `RenderEngine.applyStep`.
3. Buat panel SwiftUI di `Features/...`, pakai `vm.setPending` untuk pratinjau dan `vm.commit` untuk menyimpan.
4. Tambah tombol di bilah bawah `EditorView` dan tes di `Tests/`.
