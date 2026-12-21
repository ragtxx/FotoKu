import UIKit
import CoreGraphics

/// Kategori stiker.
enum StickerCategory: String, CaseIterable, Identifiable {
    case hats
    case glasses
    case face
    case love
    case sky
    case arrows
    case party
    case nature
    case frames

    var id: String { return rawValue }

    var title: String {
        switch self {
        case .hats: return L("Topi")
        case .glasses: return L("Kacamata")
        case .face: return L("Wajah")
        case .love: return L("Cinta")
        case .sky: return L("Bintang & Langit")
        case .arrows: return L("Panah & Tanda")
        case .party: return L("Pesta")
        case .nature: return L("Alam")
        case .frames: return L("Bingkai")
        }
    }
}

/// Satu stiker vektor: digambar dengan kode, tanpa berkas gambar.
struct StickerDef: Identifiable {
    let id: String
    let name: String
    let category: StickerCategory
    let draw: (StickerPen) -> Void
}

/// Namespace fungsi gambar stiker (isinya ada di StickerDrawingsA/B/C).
enum StickerDrawings {
}

enum StickerLibrary {
    /// Semua stiker vektor (68), dalam 9 kategori.
    static let all: [StickerDef] = buildAll()

    private static let byID: [String: StickerDef] = {
        var map: [String: StickerDef] = [:]
        for def in StickerLibrary.all {
            map[def.id] = def
        }
        return map
    }()

    static func definition(id: String) -> StickerDef? {
        return byID[id]
    }

    static func stickers(in category: StickerCategory) -> [StickerDef] {
        return all.filter { $0.category == category }
    }

    private static let thumbnailCache = NSCache<NSString, UIImage>()

    /// Gambar kecil untuk daftar pilihan stiker.
    static func thumbnail(id: String) -> UIImage? {
        let key = id as NSString
        if let cached = thumbnailCache.object(forKey: key) {
            return cached
        }
        guard let image = StickerRenderer.render(StickerSpec(id: id, isEmoji: false), flipX: false, side: 112) else {
            return nil
        }
        thumbnailCache.setObject(image, forKey: key)
        return image
    }

    // MARK: Pendaftaran

    private static func buildAll() -> [StickerDef] {
        var list: [StickerDef] = []

        func add(_ id: String, _ name: String, _ category: StickerCategory, _ draw: @escaping (StickerPen) -> Void) {
            list.append(StickerDef(id: id, name: name, category: category, draw: draw))
        }

        // Topi
        add("hat_party", "Topi Pesta", .hats, StickerDrawings.hatParty)
        add("hat_cowboy", "Topi Koboi", .hats, StickerDrawings.hatCowboy)
        add("hat_santa", "Topi Natal", .hats, StickerDrawings.hatSanta)
        add("hat_witch", "Topi Penyihir", .hats, StickerDrawings.hatWitch)
        add("hat_crown", "Mahkota", .hats, StickerDrawings.hatCrown)
        add("hat_beanie", "Kupluk", .hats, StickerDrawings.hatBeanie)
        add("hat_top", "Topi Tinggi", .hats, StickerDrawings.hatTop)
        add("hat_straw", "Topi Jerami", .hats, StickerDrawings.hatStraw)

        // Kacamata
        add("gl_round", "Kacamata Bulat", .glasses, StickerDrawings.glRound)
        add("gl_sun", "Kacamata Hitam", .glasses, StickerDrawings.glSun)
        add("gl_square", "Kacamata Kotak", .glasses, StickerDrawings.glSquare)
        add("gl_heart", "Kacamata Hati", .glasses, StickerDrawings.glHeart)
        add("gl_star", "Kacamata Bintang", .glasses, StickerDrawings.glStar)
        add("gl_aviator", "Kacamata Pilot", .glasses, StickerDrawings.glAviator)
        add("gl_monocle", "Monokel", .glasses, StickerDrawings.glMonocle)
        add("gl_3d", "Kacamata 3D", .glasses, StickerDrawings.gl3D)

        // Wajah
        add("ms_curly", "Kumis Melengkung", .face, StickerDrawings.msCurly)
        add("ms_thick", "Kumis Tebal", .face, StickerDrawings.msThick)
        add("ms_thin", "Kumis Tipis", .face, StickerDrawings.msThin)
        add("beard", "Jenggot", .face, StickerDrawings.beard)
        add("nose_clown", "Hidung Badut", .face, StickerDrawings.noseClown)
        add("lips", "Bibir", .face, StickerDrawings.lips)
        add("eyes_googly", "Mata Lucu", .face, StickerDrawings.eyesGoogly)
        add("eyebrows", "Alis Tebal", .face, StickerDrawings.eyebrows)

        // Cinta
        add("hr_red", "Hati Merah", .love, StickerDrawings.hrRed)
        add("hr_broken", "Hati Patah", .love, StickerDrawings.hrBroken)
        add("hr_arrow", "Hati Panah", .love, StickerDrawings.hrArrow)
        add("hr_outline", "Hati Garis", .love, StickerDrawings.hrOutline)
        add("hr_two", "Dua Hati", .love, StickerDrawings.hrTwo)
        add("hr_letter", "Surat Cinta", .love, StickerDrawings.hrLetter)
        add("hr_ring", "Cincin", .love, StickerDrawings.hrRing)
        add("hr_rose", "Mawar", .love, StickerDrawings.hrRose)

        // Bintang dan langit
        add("st_five", "Bintang", .sky, StickerDrawings.stFive)
        add("st_round", "Bintang Bulat", .sky, StickerDrawings.stRound)
        add("st_sparkle", "Kilau", .sky, StickerDrawings.stSparkle)
        add("st_bolt", "Petir", .sky, StickerDrawings.stBolt)
        add("sk_moon", "Bulan Sabit", .sky, StickerDrawings.skMoon)
        add("sk_sun", "Matahari", .sky, StickerDrawings.skSun)
        add("sk_cloud", "Awan", .sky, StickerDrawings.skCloud)
        add("sk_rainbow", "Pelangi", .sky, StickerDrawings.skRainbow)

        // Panah dan tanda
        add("ar_straight", "Panah Lurus", .arrows, StickerDrawings.arStraight)
        add("ar_curve", "Panah Lengkung", .arrows, StickerDrawings.arCurve)
        add("ar_double", "Panah Ganda", .arrows, StickerDrawings.arDouble)
        add("mk_excl", "Tanda Seru", .arrows, StickerDrawings.mkExcl)
        add("mk_question", "Tanda Tanya", .arrows, StickerDrawings.mkQuestion)
        add("mk_check", "Centang", .arrows, StickerDrawings.mkCheck)
        add("mk_cross", "Silang", .arrows, StickerDrawings.mkCross)
        add("mk_ring", "Lingkaran Sorot", .arrows, StickerDrawings.mkRing)

        // Pesta
        add("pt_balloon", "Balon Udara", .party, StickerDrawings.ptBalloon)
        add("pt_gift", "Hadiah", .party, StickerDrawings.ptGift)
        add("pt_cake", "Kue Ulang Tahun", .party, StickerDrawings.ptCake)
        add("pt_confetti", "Konfeti", .party, StickerDrawings.ptConfetti)
        add("pt_firework", "Kembang Api", .party, StickerDrawings.ptFirework)
        add("pt_mask", "Topeng", .party, StickerDrawings.ptMask)
        add("pt_bowtie", "Dasi Kupu-kupu", .party, StickerDrawings.ptBowtie)
        add("pt_trophy", "Piala", .party, StickerDrawings.ptTrophy)

        // Alam
        add("nt_leaf", "Daun", .nature, StickerDrawings.ntLeaf)
        add("nt_flower", "Bunga", .nature, StickerDrawings.ntFlower)
        add("nt_tree", "Pohon", .nature, StickerDrawings.ntTree)
        add("nt_drop", "Tetesan Air", .nature, StickerDrawings.ntDrop)
        add("nt_flame", "Api", .nature, StickerDrawings.ntFlame)
        add("nt_snow", "Kepingan Salju", .nature, StickerDrawings.ntSnow)
        add("nt_mountain", "Gunung", .nature, StickerDrawings.ntMountain)
        add("nt_paw", "Jejak Kaki", .nature, StickerDrawings.ntPaw)

        // Bingkai
        add("fr_ribbon", "Pita Judul", .frames, StickerDrawings.frRibbon)
        add("fr_tape", "Selotip", .frames, StickerDrawings.frTape)
        add("fr_tag", "Label", .frames, StickerDrawings.frTag)
        add("fr_corners", "Sudut Foto", .frames, StickerDrawings.frCorners)

        return list
    }

    // MARK: Emoji sistem

    static let emoji: [String] = [
        "😀", "😂", "😍", "😎", "🥰", "😜", "🤩", "😇",
        "😴", "🤔", "😱", "😡", "😭", "🥳", "🤪", "😈",
        "❤️", "🧡", "💛", "💚", "💙", "💜", "💖", "💔",
        "✨", "⭐", "🌟", "🔥", "💯", "💥", "🎉", "🎊",
        "👍", "👏", "🙌", "🙏", "💪", "✌️", "👌", "🤞",
        "🐶", "🐱", "🐼", "🦄", "🐵", "🐰", "🦋", "🐥",
        "🍕", "🍔", "🍦", "🍰", "🍓", "🍉", "☕", "🍺",
        "🎈", "🎁", "🌸", "🌹", "🌈", "☀️", "🌙", "⚡",
        "🌴", "🏖️", "📷", "🎵", "👑", "💎", "🚀", "🏆"
    ]
}

/// Menggambar stiker (vektor atau emoji) menjadi bitmap persegi.
enum StickerRenderer {

    static func render(_ spec: StickerSpec, flipX: Bool, side: CGFloat) -> UIImage? {
        let s = max(8.0, ceil(side))
        let size = CGSize(width: s, height: s)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            if flipX {
                cg.translateBy(x: size.width, y: 0)
                cg.scaleBy(x: -1, y: 1)
            }
            if spec.isEmoji {
                drawEmoji(spec.id, side: s)
            } else if let def = StickerLibrary.definition(id: spec.id) {
                let inset = s * 0.03
                let rect = CGRect(x: inset, y: inset, width: s - inset * 2.0, height: s - inset * 2.0)
                def.draw(StickerPen(ctx: cg, rect: rect))
            }
        }
    }

    private static func drawEmoji(_ emoji: String, side: CGFloat) {
        let font = UIFont.systemFont(ofSize: side * 0.78)
        var attrs: [NSAttributedString.Key: Any] = [:]
        attrs[NSAttributedString.Key.font] = font
        let text = emoji as NSString
        let size = text.size(withAttributes: attrs)
        let origin = CGPoint(x: (side - size.width) / 2.0, y: (side - size.height) / 2.0)
        text.draw(at: origin, withAttributes: attrs)
    }
}
