import SwiftUI
import UIKit
import CoreImage

/// Warna yang bisa disimpan sebagai JSON (komponen sRGB 0...1).
struct RGBAColor: Codable, Equatable, Hashable {
    var r: Double
    var g: Double
    var b: Double
    var a: Double

    init(r: Double, g: Double, b: Double, a: Double = 1.0) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    init(_ color: UIColor) {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        if color.getRed(&red, green: &green, blue: &blue, alpha: &alpha) {
            // Warna dari pemilih warna bisa sedikit di luar 0...1 (ruang warna luas): dipotong.
            self.init(r: RGBAColor.clamp01(Double(red)),
                      g: RGBAColor.clamp01(Double(green)),
                      b: RGBAColor.clamp01(Double(blue)),
                      a: RGBAColor.clamp01(Double(alpha)))
        } else {
            var white: CGFloat = 0
            if color.getWhite(&white, alpha: &alpha) {
                let w = RGBAColor.clamp01(Double(white))
                self.init(r: w, g: w, b: w, a: RGBAColor.clamp01(Double(alpha)))
            } else {
                self.init(r: 0, g: 0, b: 0, a: 1)
            }
        }
    }

    static func clamp01(_ v: Double) -> Double {
        return min(max(v, 0.0), 1.0)
    }

    init(swiftUI color: Color) {
        self.init(UIColor(color))
    }

    var uiColor: UIColor {
        return UIColor(red: CGFloat(r), green: CGFloat(g), blue: CGFloat(b), alpha: CGFloat(a))
    }

    var cgColor: CGColor {
        return uiColor.cgColor
    }

    var ciColor: CIColor {
        return CIColor(red: CGFloat(r), green: CGFloat(g), blue: CGFloat(b), alpha: CGFloat(a))
    }

    var swiftUIColor: Color {
        return Color(.sRGB, red: r, green: g, blue: b, opacity: a)
    }

    func withAlpha(_ alpha: Double) -> RGBAColor {
        return RGBAColor(r: r, g: g, b: b, a: alpha)
    }

    /// Kecerahan relatif (0...1), dipakai untuk memilih warna teks yang kontras.
    var luminance: Double {
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
    }

    static let white = RGBAColor(r: 1, g: 1, b: 1)
    static let black = RGBAColor(r: 0, g: 0, b: 0)
    static let clear = RGBAColor(r: 0, g: 0, b: 0, a: 0)
    static let red = RGBAColor(r: 0.93, g: 0.22, b: 0.22)
    static let orange = RGBAColor(r: 1.0, g: 0.6, b: 0.1)
    static let yellow = RGBAColor(r: 1.0, g: 0.85, b: 0.15)
    static let green = RGBAColor(r: 0.2, g: 0.75, b: 0.35)
    static let blue = RGBAColor(r: 0.2, g: 0.5, b: 0.95)
    static let purple = RGBAColor(r: 0.6, g: 0.35, b: 0.9)
    static let pink = RGBAColor(r: 1.0, g: 0.4, b: 0.65)
}
