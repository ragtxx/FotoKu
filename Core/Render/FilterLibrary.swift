import CoreImage
import CoreGraphics

/// Definisi satu efek instan. Nama dan kategori memakai teks Indonesia (kunci terjemahan).
/// `blends` = hasil dicampur dengan gambar asli sesuai kekuatan; bila false, efek memakai
/// `params.strength` sendiri (mis. ukuran blok piksel).
struct EffectDef: Identifiable {
    let id: String
    let name: String
    let category: String
    var usesColor: Bool = false
    var usesColor2: Bool = false
    var usesCenter: Bool = false
    var blends: Bool = true
    var defaultColor: RGBAColor? = nil
    var defaultColor2: RGBAColor? = nil
    let make: (CIImage, EffectParams) -> CIImage
}

enum FilterLibrary {

    static let categories: [String] = ["Dasar", "Warna", "Film & Retro", "Seni", "Fokus", "Khusus"]

    static let all: [EffectDef] = [
        // Dasar
        EffectDef(id: "mono", name: "Hitam Putih", category: "Dasar",
                  make: { img, _ in img.fk("CIPhotoEffectMono") }),
        EffectDef(id: "sepia", name: "Sepia", category: "Dasar",
                  make: { img, _ in img.fk("CISepiaTone", ["inputIntensity": 1.0]) }),
        EffectDef(id: "noir", name: "Noir", category: "Dasar",
                  make: { img, _ in img.fk("CIPhotoEffectNoir") }),
        EffectDef(id: "tonal", name: "Tonal", category: "Dasar",
                  make: { img, _ in img.fk("CIPhotoEffectTonal") }),

        // Warna
        EffectDef(id: "boost", name: "Semarak", category: "Warna",
                  make: { img, _ in FX.boost(img) }),
        EffectDef(id: "vivid", name: "Segar", category: "Warna",
                  make: { img, _ in FX.vivid(img) }),
        EffectDef(id: "popcolor", name: "Warna Meledak", category: "Warna",
                  make: { img, _ in FX.popColor(img) }),
        EffectDef(id: "warm", name: "Hangat", category: "Warna",
                  make: { img, _ in FX.channelGains(img, r: 1.12, g: 1.0, b: 0.86) }),
        EffectDef(id: "cool", name: "Sejuk", category: "Warna",
                  make: { img, _ in FX.channelGains(img, r: 0.88, g: 1.0, b: 1.14) }),
        EffectDef(id: "fauxhdr", name: "Detail Tajam", category: "Warna",
                  make: { img, _ in FX.fauxHDR(img) }),
        EffectDef(id: "duotone", name: "Dua Warna", category: "Warna",
                  usesColor: true, usesColor2: true,
                  defaultColor: RGBAColor(r: 0.10, g: 0.05, b: 0.35),
                  defaultColor2: RGBAColor(r: 1.0, g: 0.65, b: 0.55),
                  make: { img, p in FX.duotone(img, p) }),
        EffectDef(id: "colorize", name: "Satu Warna", category: "Warna",
                  usesColor: true,
                  defaultColor: RGBAColor(r: 0.85, g: 0.55, b: 0.25),
                  make: { img, p in FX.colorize(img, p) }),
        EffectDef(id: "tint", name: "Selubung Warna", category: "Warna",
                  usesColor: true,
                  defaultColor: RGBAColor(r: 0.25, g: 0.6, b: 1.0),
                  make: { img, p in FX.tint(img, p) }),

        // Film & Retro
        EffectDef(id: "instant", name: "Kilat", category: "Film & Retro",
                  make: { img, _ in img.fk("CIPhotoEffectInstant") }),
        EffectDef(id: "film", name: "Seluloid", category: "Film & Retro",
                  make: { img, _ in img.fk("CIPhotoEffectTransfer") }),
        EffectDef(id: "chrome", name: "Krom", category: "Film & Retro",
                  make: { img, _ in img.fk("CIPhotoEffectChrome") }),
        EffectDef(id: "fade", name: "Memudar", category: "Film & Retro",
                  make: { img, _ in img.fk("CIPhotoEffectFade") }),
        EffectDef(id: "process", name: "Proses Lama", category: "Film & Retro",
                  make: { img, _ in img.fk("CIPhotoEffectProcess") }),
        EffectDef(id: "filmgrain", name: "Butir Film", category: "Film & Retro",
                  make: { img, _ in FX.filmGrain(img) }),
        EffectDef(id: "lomo", name: "Kamera Plastik", category: "Film & Retro",
                  make: { img, _ in FX.lomo(img) }),
        EffectDef(id: "crossprocess", name: "Silang Warna", category: "Film & Retro",
                  make: { img, _ in FX.crossProcess(img) }),
        EffectDef(id: "fading", name: "Warna Luntur", category: "Film & Retro",
                  make: { img, _ in FX.fading(img) }),

        // Seni
        EffectDef(id: "popart", name: "Poster Pop", category: "Seni",
                  make: { img, _ in FX.popArt(img) }),
        EffectDef(id: "posterize", name: "Poster", category: "Seni",
                  make: { img, _ in FX.posterize(img) }),
        EffectDef(id: "comic", name: "Komik", category: "Seni",
                  make: { img, _ in img.fk("CIComicEffect") }),
        EffectDef(id: "pencil", name: "Sketsa Pensil", category: "Seni",
                  make: { img, _ in FX.pencil(img) }),
        EffectDef(id: "outline", name: "Garis Tepi", category: "Seni",
                  make: { img, _ in FX.outline(img) }),
        EffectDef(id: "crystallize", name: "Kristal", category: "Seni",
                  make: { img, _ in FX.crystallize(img) }),
        EffectDef(id: "pointillize", name: "Titik Warna", category: "Seni",
                  make: { img, _ in FX.pointillize(img) }),
        EffectDef(id: "halftone", name: "Raster", category: "Seni",
                  make: { img, _ in FX.halftone(img) }),
        EffectDef(id: "hexel", name: "Mosaik", category: "Seni",
                  make: { img, _ in FX.hexel(img) }),
        EffectDef(id: "pixelize", name: "Piksel", category: "Seni",
                  blends: false,
                  make: { img, p in FX.pixelize(img, p) }),

        // Fokus
        EffectDef(id: "focalblur", name: "Fokus Bulat", category: "Fokus",
                  usesCenter: true,
                  make: { img, p in FX.focalBlur(img, p) }),
        EffectDef(id: "tiltshift", name: "Miniatur", category: "Fokus",
                  usesCenter: true,
                  make: { img, p in FX.tiltShift(img, p) }),
        EffectDef(id: "circlesplash", name: "Lingkaran Warna", category: "Fokus",
                  usesCenter: true,
                  make: { img, p in FX.circleSplash(img, p) }),

        // Khusus
        EffectDef(id: "gritty", name: "Kasar", category: "Khusus",
                  make: { img, _ in FX.gritty(img) }),
        EffectDef(id: "neon", name: "Neon", category: "Khusus",
                  make: { img, _ in FX.neon(img) }),
        EffectDef(id: "heatmap", name: "Peta Panas", category: "Khusus",
                  make: { img, _ in FX.heatMap(img) }),
        EffectDef(id: "xray", name: "Sinar Tembus", category: "Khusus",
                  make: { img, _ in FX.xray(img) }),
        EffectDef(id: "glow", name: "Cahaya", category: "Khusus",
                  make: { img, _ in FX.glow(img) }),
        EffectDef(id: "softglow", name: "Cahaya Lembut", category: "Khusus",
                  make: { img, _ in FX.softGlow(img) })
    ]

    static func def(for id: String) -> EffectDef? {
        return all.first(where: { $0.id == id })
    }

    static func effects(in category: String) -> [EffectDef] {
        return all.filter { $0.category == category }
    }

    static func displayName(for id: String) -> String {
        if let d = def(for: id) { return L(d.name) }
        return id
    }

    /// Parameter awal saat efek dipilih (warna bawaan efek berwarna).
    static func defaultParams(for def: EffectDef) -> EffectParams {
        var p = EffectParams(id: def.id, strength: 1.0)
        p.color = def.defaultColor
        p.color2 = def.defaultColor2
        if def.usesCenter {
            p.centerX = 0.5
            p.centerY = 0.5
        }
        return p
    }

    static func apply(_ p: EffectParams, to img: CIImage) -> CIImage {
        guard let d = def(for: p.id) else { return img }
        let strength = fkClamp(p.strength, 0, 1)
        if strength <= 0.001 { return img }
        let full = d.make(img, p).cropped(to: img.extent)
        let out = d.blends ? img.fkBlended(with: full, amount: strength) : full
        return out.cropped(to: img.extent)
    }
}
