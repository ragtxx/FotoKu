import Foundation
import CoreGraphics

// Model data non-destruktif. Semua koordinat dan ukuran dinormalisasi (pecahan 0...1)
// terhadap bingkai gambar pada tahap itu, sehingga pratinjau (resolusi layar) dan
// ekspor (resolusi penuh) memakai data yang sama.
//
// Aturan kompatibilitas berkas proyek:
// - Properti baru di versi berikutnya HARUS bertipe Optional agar berkas lama tetap terbaca.

// MARK: - Penyesuaian warna

struct AdjustParams: Codable, Equatable {
    var brightness: Double = 0     // -1...1
    var contrast: Double = 0       // -1...1
    var exposure: Double = 0       // -1...1 (dipetakan ke -2...2 EV)
    var shadows: Double = 0        // -1...1
    var highlights: Double = 0     // -1...1
    var saturation: Double = 0     // -1...1
    var hue: Double = 0            // -1...1 (dipetakan ke -180...180 derajat)
    var temperature: Double = 0    // -1...1 (positif = lebih hangat)
    var tint: Double = 0           // -1...1 (positif = lebih magenta)
    var sharpness: Double = 0      // 0...1
    var blur: Double = 0           // 0...1
    var vignette: Double = 0       // 0...1
    var spotlight: Double = 0      // 0...1
    var matte: Double = 0          // 0...1
    var invert: Bool = false
    var grayscale: Bool = false

    var isIdentity: Bool {
        return self == AdjustParams()
    }
}

// MARK: - Efek instan

struct EffectParams: Codable, Equatable {
    var id: String
    var strength: Double = 1.0
    var color: RGBAColor? = nil
    var color2: RGBAColor? = nil
    var centerX: Double? = nil
    var centerY: Double? = nil
}

// MARK: - Distorsi

enum DistortKind: String, Codable, CaseIterable {
    case bulge          // amount > 0 menggembung, < 0 mencubit
    case twirl
    case spherize
    case circularWrap
    case dizziness
    case stretchH
    case stretchV
}

struct DistortParams: Codable, Equatable {
    var kind: DistortKind
    var amount: Double = 0.5       // -1...1
    var centerX: Double = 0.5
    var centerY: Double = 0.5
    var radius: Double = 0.4       // pecahan sisi terpendek
}

// MARK: - Transformasi

struct CropParams: Codable, Equatable {
    var x: Double = 0              // sudut kiri atas, pecahan lebar (bingkai setelah diluruskan)
    var y: Double = 0
    var w: Double = 1
    var h: Double = 1
    var angle: Double = 0          // derajat, searah jarum jam
}

struct RotateFreeParams: Codable, Equatable {
    var angle: Double = 0          // derajat, searah jarum jam
    var expand: Bool = true
    var fill: RGBAColor = RGBAColor.clear
}

struct ResizeParams: Codable, Equatable {
    var sx: Double = 1
    var sy: Double = 1
}

struct BorderParams: Codable, Equatable {
    var left: Double = 0.05        // pecahan sisi terpendek
    var top: Double = 0.05
    var right: Double = 0.05
    var bottom: Double = 0.05
    var color: RGBAColor = RGBAColor.white
}

/// Perspektif: sisi foto dipersempit seperti dilihat dari sudut (mis. meluruskan gedung yang
/// tampak miring). Semua sudut hanya bergeser ke dalam, jadi hasilnya tidak pernah keluar bingkai.
struct PerspectiveParams: Codable, Equatable {
    /// -1...1. Positif: sisi atas menyempit. Negatif: sisi bawah menyempit.
    var vertical: Double = 0
    /// -1...1. Positif: sisi kiri menyempit. Negatif: sisi kanan menyempit.
    var horizontal: Double = 0
    /// Potong otomatis sudut yang kosong (hasilnya tetap berperbandingan sama dengan foto semula).
    var autoCrop: Bool = true

    var isIdentity: Bool {
        return abs(vertical) < 0.0005 && abs(horizontal) < 0.0005
    }
}

/// Skala, regang, putar, dan geser isi foto di dalam bingkai yang sama (ukuran foto tidak berubah).
/// Bagian yang tidak tertutup isi menjadi transparan; bagian yang keluar bingkai terpotong.
struct ScaleRotateParams: Codable, Equatable {
    var scale: Double = 1          // 0.25...4, sama ke semua arah
    var stretchX: Double = 1       // 0.25...4, tambahan pada lebar
    var stretchY: Double = 1       // 0.25...4, tambahan pada tinggi
    var angle: Double = 0          // derajat, searah jarum jam
    var offsetX: Double = 0        // pecahan lebar bingkai; positif = ke kanan
    var offsetY: Double = 0        // pecahan tinggi bingkai; positif = ke bawah

    var isIdentity: Bool {
        return abs(scale - 1.0) < 0.0005 && abs(stretchX - 1.0) < 0.0005
            && abs(stretchY - 1.0) < 0.0005 && abs(angle) < 0.05
            && abs(offsetX) < 0.0005 && abs(offsetY) < 0.0005
    }
}

// MARK: - Warna lanjut

/// Satu titik kontrol kurva nada. Kedua sumbu 0...1 (pada grafik, y makin besar makin ke atas).
struct CurvePoint: Codable, Equatable {
    var x: Double
    var y: Double
}

/// Kurva nada: kurva utama (semua warna sekaligus) ditambah kurva per saluran merah, hijau, dan biru.
/// Titik terurut menurut x. Semua titik pada garis y = x berarti tidak ada perubahan.
struct CurvesParams: Codable, Equatable {
    var master: [CurvePoint] = CurvesParams.straight
    var red: [CurvePoint] = CurvesParams.straight
    var green: [CurvePoint] = CurvesParams.straight
    var blue: [CurvePoint] = CurvesParams.straight

    /// Lima titik pada garis lurus: kurva awal tanpa perubahan.
    static let straight: [CurvePoint] = [
        CurvePoint(x: 0, y: 0), CurvePoint(x: 0.25, y: 0.25), CurvePoint(x: 0.5, y: 0.5),
        CurvePoint(x: 0.75, y: 0.75), CurvePoint(x: 1, y: 1)
    ]

    static func isStraight(_ points: [CurvePoint]) -> Bool {
        for p in points where abs(p.y - p.x) > 0.002 {
            return false
        }
        return true
    }

    var isIdentity: Bool {
        return CurvesParams.isStraight(master) && CurvesParams.isStraight(red)
            && CurvesParams.isStraight(green) && CurvesParams.isStraight(blue)
    }
}

/// Penyesuaian RGB: penguat (gain) tiap saluran warna. Positif menguatkan, negatif melemahkan.
struct RGBAdjustParams: Codable, Equatable {
    var red: Double = 0            // -1...1
    var green: Double = 0          // -1...1
    var blue: Double = 0           // -1...1

    var isIdentity: Bool {
        return abs(red) < 0.0005 && abs(green) < 0.0005 && abs(blue) < 0.0005
    }
}

/// Warna untuk area terang (sorotan) dan area sedang (midtone). Jumlah 0 = tidak ada warna.
struct ToneColorParams: Codable, Equatable {
    var highlightColor: RGBAColor = RGBAColor(r: 1.0, g: 0.78, b: 0.4)
    var highlightAmount: Double = 0    // 0...1
    var midtoneColor: RGBAColor = RGBAColor(r: 0.3, g: 0.62, b: 0.95)
    var midtoneAmount: Double = 0      // 0...1

    var isIdentity: Bool {
        return highlightAmount < 0.0005 && midtoneAmount < 0.0005
    }
}

/// Bingkai polos di dalam foto (ukuran foto tetap) dan/atau sudut membulat (sudut menjadi transparan).
struct FrameParams: Codable, Equatable {
    var thickness: Double = 0.04       // pecahan sisi terpendek, 0...0.3
    var cornerRadius: Double = 0       // pecahan sisi terpendek, 0...0.5
    var color: RGBAColor = RGBAColor.white

    var isIdentity: Bool {
        return thickness < 0.0005 && cornerRadius < 0.0005
    }
}

// MARK: - Kuas

enum StrokeKind: String, Codable {
    case color
    case gray
    case eraser
}

struct StrokePoint: Codable, Equatable {
    var x: Double
    var y: Double
    var p: Double = 1.0            // tekanan 0...1
}

struct StrokeSpec: Codable, Equatable, Identifiable {
    var id: UUID = UUID()
    var kind: StrokeKind = .color
    var color: RGBAColor = RGBAColor(r: 1.0, g: 0.25, b: 0.3)
    var size: Double = 0.03        // diameter, pecahan lebar kanvas
    var hardness: Double = 0.8     // 0...1
    var opacity: Double = 1.0
    var points: [StrokePoint] = []
}

// MARK: - Seleksi (mask)

/// Area terpilih. Gabungan area dasar (bitmap abu-abu di assets/, mis. hasil potong latar)
/// dan coretan tambah/hapus. Putih pada mask = terpilih; efek hanya berlaku di sana.
/// Koordinat coretan dinormalisasi terhadap bingkai gambar saat seleksi dibuat.
struct SelectionSpec: Codable, Equatable {
    var baseMaskID: String? = nil      // nama berkas mask di assets/ proyek
    var strokes: [StrokeSpec] = []     // .eraser = hapus sebagian; jenis lain menambah area
    var invert: Bool = false           // balik: yang terpilih jadi tidak terpilih, dan sebaliknya
    var feather: Double = 0            // 0...1, kelembutan tepi

    /// Seleksi tanpa isi dianggap tidak ada (efek berlaku di seluruh foto).
    var hasContent: Bool {
        if baseMaskID != nil { return true }
        for stroke in strokes {
            if stroke.kind != StrokeKind.eraser && !stroke.points.isEmpty { return true }
        }
        return false
    }
}

// MARK: - Objek (teks, balon, stiker, foto sisipan)

enum ObjectType: String, Codable {
    case text
    case bubble
    case sticker
    case image
}

/// Cara foto sisipan dipadukan dengan gambar di bawahnya.
enum ImageBlend: String, Codable, CaseIterable {
    case normal     // menumpuk biasa
    case multiply   // gandakan: menggelapkan
    case add        // tambah: mencerahkan
    case replace    // ganti: menimpa piksel di bawahnya; bagian transparan ikut melubangi
}

/// Foto sisipan (foto kedua atau potongan dari album Cutouts). Berkasnya ada di assets/ proyek.
struct ImageSpec: Codable, Equatable {
    var assetID: String                 // nama berkas di assets/ proyek
    var aspect: Double = 1.0            // lebar dibagi tinggi
    var blend: ImageBlend = ImageBlend.normal
    var widthFraction: Double = 0.5     // lebar pada skala 1, pecahan lebar kanvas
}

struct TextSpec: Codable, Equatable {
    var string: String = "Teks"
    var fontName: String = ""      // kosong = font sistem
    var design: Int = 0            // 0 standar, 1 serif, 2 bulat, 3 monospasi (font sistem saja)
    var bold: Bool = true
    var italic: Bool = false
    var fontSize: Double = 0.09    // pecahan lebar kanvas
    var lineSpacing: Double = 0    // pecahan ukuran font
    var alignment: Int = 1         // 0 kiri, 1 tengah, 2 kanan
    var fill: RGBAColor = RGBAColor.white
    var strokeOn: Bool = true
    var strokeWidth: Double = 0.1  // pecahan ukuran font
    var strokeColor: RGBAColor = RGBAColor.black
    var shadowOn: Bool = false
    var shadowColor: RGBAColor = RGBAColor(r: 0, g: 0, b: 0, a: 0.6)
    var shadowX: Double = 0.04     // pecahan ukuran font
    var shadowY: Double = 0.06
    var shadowBlur: Double = 0.08
    var maxWidth: Double = 0.85    // lebar pembungkus teks, pecahan lebar kanvas
}

extension TextSpec {
    /// Gaya bawaan untuk teks di dalam balon kata.
    static var bubbleDefault: TextSpec {
        var t = TextSpec()
        t.string = "Halo!"
        t.fill = RGBAColor.black
        t.strokeOn = false
        t.bold = false
        t.fontSize = 0.06
        t.maxWidth = 0.4
        return t
    }
}

enum BubbleStyle: String, Codable, CaseIterable {
    case speech
    case thought
    case scream
    case whisper
}

enum BubbleShape: String, Codable, CaseIterable {
    case round
    case square
}

struct BubbleSpec: Codable, Equatable {
    var style: BubbleStyle = .speech
    var shape: BubbleShape = .round
    var text: TextSpec = TextSpec.bubbleDefault
    var fill: RGBAColor = RGBAColor.white
    var border: RGBAColor = RGBAColor.black
    var borderWidth: Double = 0.006   // pecahan lebar kanvas
    var tailX: Double = -0.25         // ujung ekor relatif terhadap pusat balon, satuan lebar balon
    var tailY: Double = 0.85          // satuan tinggi balon
}

struct StickerSpec: Codable, Equatable {
    var id: String                    // id stiker vektor, atau karakter emoji
    var isEmoji: Bool = false
}

struct CanvasObject: Codable, Equatable, Identifiable {
    var id: UUID = UUID()
    var type: ObjectType
    var cx: Double = 0.5              // pusat, pecahan lebar kanvas
    var cy: Double = 0.5              // pusat, pecahan tinggi kanvas (ke bawah)
    var scale: Double = 1.0
    var rotation: Double = 0          // radian, searah jarum jam di layar
    var opacity: Double = 1.0
    var flipX: Bool = false
    var text: TextSpec? = nil
    var bubble: BubbleSpec? = nil
    var sticker: StickerSpec? = nil
    var image: ImageSpec? = nil
}

// MARK: - Retouch

/// Cara kuas warp bekerja.
enum WarpMode: String, Codable, CaseIterable {
    case push      // dorong: bagian foto mengikuti arah seretan jari
    case grow      // kembang: membesarkan bagian di bawah kuas
    case shrink    // kempis: mengecilkan bagian di bawah kuas
}

/// Satu titik mata merah: pusat (0...1, y ke bawah) dan jari-jari (pecahan sisi terpendek gambar).
struct RedEyeSpot: Codable, Equatable {
    var x: Double
    var y: Double
    var radius: Double = 0.03
}

/// Parameter langkah retouch. Koordinat dinormalisasi terhadap bingkai gambar (y ke bawah).
struct RetouchSpec: Codable, Equatable {
    /// Coretan kuas (klon, kuas riwayat, warp). `size` = diameter, pecahan lebar gambar.
    var strokes: [StrokeSpec] = []
    /// Kekuatan langkah, 0...1.
    var strength: Double = 1.0
    /// Klon: (titik sumber - titik tujuan), dibagi lebar (x) dan tinggi (y) gambar.
    var offsetX: Double = 0
    var offsetY: Double = 0
    /// Kuas riwayat: gambar sumber = hasil setelah sekian langkah pertama (0 = foto asli).
    var sourceStepCount: Int = 0
    /// Warp: cara kerja kuas.
    var warpMode: WarpMode = WarpMode.push
    /// Mata merah: titik-titik yang diperbaiki.
    var spots: [RedEyeSpot] = []
}

// MARK: - Langkah

enum StepKind: String, Codable {
    case adjust
    case effect
    case distort
    case crop
    case rotate90
    case rotateFree
    case flip
    case resize
    case border
    case paint
    case bake
    case cutout        // bagian di luar seleksi dibuat transparan
    case background    // area transparan diisi warna
    case clone         // salin bagian foto lain ke area yang dilukis
    case historyPaint  // pulihkan area yang dilukis ke keadaan beberapa langkah sebelumnya
    case warp          // geser, kembangkan, atau kempiskan bagian foto dengan kuas
    case redEye        // perbaiki mata merah di titik yang diketuk
    case perspective   // sempitkan sisi foto (perspektif)
    case scaleRotate   // skala, regang, putar, dan geser isi foto dalam bingkai yang sama
    case curves        // kurva nada (utama dan per saluran warna)
    case rgbAdjust     // penguat merah, hijau, biru
    case toneColor     // warna pada sorotan dan midtone
    case frame         // bingkai polos di dalam foto dan sudut membulat
}

/// Satu langkah pada daftar operasi. Hanya satu muatan yang terisi sesuai `kind`.
struct EditStep: Codable, Equatable, Identifiable {
    var id: UUID = UUID()
    var kind: StepKind
    var adjust: AdjustParams? = nil
    var effect: EffectParams? = nil
    var distort: DistortParams? = nil
    var crop: CropParams? = nil
    var quarterTurns: Int? = nil
    var rotateFree: RotateFreeParams? = nil
    var flipH: Bool? = nil
    var flipV: Bool? = nil
    var resize: ResizeParams? = nil
    var border: BorderParams? = nil
    var paint: [StrokeSpec]? = nil
    var objects: [CanvasObject]? = nil
    var maskID: String? = nil
    /// Bila ada, efek langkah ini hanya berlaku di area terpilih (warna, efek, distorsi).
    /// Untuk langkah `cutout`, ini area yang dipertahankan.
    var selection: SelectionSpec? = nil
    /// Warna isian (langkah `background`).
    var fill: RGBAColor? = nil
    /// Parameter retouch (langkah `clone`, `historyPaint`, `warp`, `redEye`).
    var retouch: RetouchSpec? = nil
    /// Parameter perspektif (langkah `perspective`).
    var perspective: PerspectiveParams? = nil
    /// Parameter skala, regang, dan putar (langkah `scaleRotate`).
    var scaleRotate: ScaleRotateParams? = nil
    /// Parameter kurva nada (langkah `curves`).
    var curves: CurvesParams? = nil
    /// Parameter penyesuaian RGB (langkah `rgbAdjust`).
    var rgbAdjust: RGBAdjustParams? = nil
    /// Parameter warna sorotan dan midtone (langkah `toneColor`).
    var toneColor: ToneColorParams? = nil
    /// Parameter bingkai polos dan sudut membulat (langkah `frame`).
    var frame: FrameParams? = nil
}

extension EditStep {
    static func adjusting(_ p: AdjustParams) -> EditStep {
        var s = EditStep(kind: .adjust)
        s.adjust = p
        return s
    }

    static func applyingEffect(_ p: EffectParams) -> EditStep {
        var s = EditStep(kind: .effect)
        s.effect = p
        return s
    }

    static func distorting(_ p: DistortParams) -> EditStep {
        var s = EditStep(kind: .distort)
        s.distort = p
        return s
    }

    static func cropping(_ p: CropParams) -> EditStep {
        var s = EditStep(kind: .crop)
        s.crop = p
        return s
    }

    static func rotating90(_ quarterTurns: Int) -> EditStep {
        var s = EditStep(kind: .rotate90)
        s.quarterTurns = ((quarterTurns % 4) + 4) % 4
        return s
    }

    static func rotatingFree(_ p: RotateFreeParams) -> EditStep {
        var s = EditStep(kind: .rotateFree)
        s.rotateFree = p
        return s
    }

    static func flipping(horizontal: Bool, vertical: Bool) -> EditStep {
        var s = EditStep(kind: .flip)
        s.flipH = horizontal
        s.flipV = vertical
        return s
    }

    static func resizing(_ p: ResizeParams) -> EditStep {
        var s = EditStep(kind: .resize)
        s.resize = p
        return s
    }

    static func adding(border p: BorderParams) -> EditStep {
        var s = EditStep(kind: .border)
        s.border = p
        return s
    }

    static func painting(_ strokes: [StrokeSpec]) -> EditStep {
        var s = EditStep(kind: .paint)
        s.paint = strokes
        return s
    }

    static func baking(_ objects: [CanvasObject]) -> EditStep {
        var s = EditStep(kind: .bake)
        s.objects = objects
        return s
    }

    /// Potong latar: hanya area putih pada seleksi yang dipertahankan, sisanya transparan.
    static func cuttingOut(keeping selection: SelectionSpec) -> EditStep {
        var s = EditStep(kind: .cutout)
        s.selection = selection
        return s
    }

    /// Mengisi area transparan dengan warna solid.
    static func fillingBackground(_ color: RGBAColor) -> EditStep {
        var s = EditStep(kind: .background)
        s.fill = color
        return s
    }

    /// Langkah retouch (klon, kuas riwayat, warp, mata merah).
    static func retouching(_ kind: StepKind, _ spec: RetouchSpec) -> EditStep {
        var s = EditStep(kind: kind)
        s.retouch = spec
        return s
    }

    /// Langkah perspektif.
    static func changingPerspective(_ p: PerspectiveParams) -> EditStep {
        var s = EditStep(kind: .perspective)
        s.perspective = p
        return s
    }

    /// Langkah skala, regang, putar, dan geser isi foto.
    static func scalingAndRotating(_ p: ScaleRotateParams) -> EditStep {
        var s = EditStep(kind: .scaleRotate)
        s.scaleRotate = p
        return s
    }

    /// Langkah kurva nada.
    static func applyingCurves(_ p: CurvesParams) -> EditStep {
        var s = EditStep(kind: .curves)
        s.curves = p
        return s
    }

    /// Langkah penyesuaian RGB.
    static func adjustingRGB(_ p: RGBAdjustParams) -> EditStep {
        var s = EditStep(kind: .rgbAdjust)
        s.rgbAdjust = p
        return s
    }

    /// Langkah warna sorotan dan midtone.
    static func toning(_ p: ToneColorParams) -> EditStep {
        var s = EditStep(kind: .toneColor)
        s.toneColor = p
        return s
    }

    /// Langkah bingkai polos dan sudut membulat.
    static func framing(_ p: FrameParams) -> EditStep {
        var s = EditStep(kind: .frame)
        s.frame = p
        return s
    }

    /// Langkah yang efeknya boleh dibatasi ke area terpilih.
    var isMaskable: Bool {
        switch kind {
        case .adjust, .effect, .distort, .clone, .historyPaint, .warp, .redEye, .curves, .rgbAdjust, .toneColor:
            return true
        default:
            return false
        }
    }

    /// Langkah geometri mengubah bingkai gambar, sehingga objek yang masih mengambang
    /// harus "diterapkan" lebih dulu.
    var isGeometric: Bool {
        switch kind {
        case .crop, .rotate90, .rotateFree, .flip, .resize, .border, .perspective, .scaleRotate:
            return true
        default:
            return false
        }
    }
}

// MARK: - Keadaan penyuntingan

struct EditState: Codable, Equatable {
    var steps: [EditStep] = []
    var liveObjects: [CanvasObject] = []
    var livePaint: [StrokeSpec] = []
    /// Seleksi yang sedang aktif. Langkah warna/efek/distorsi berikutnya hanya berlaku di sana.
    var selection: SelectionSpec? = nil

    var isEmpty: Bool {
        let hasSelection = selection?.hasContent ?? false
        return steps.isEmpty && liveObjects.isEmpty && livePaint.isEmpty && !hasSelection
    }
}
