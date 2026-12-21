import UIKit
import CoreGraphics

// Stiker kategori Topi, Kacamata, dan Wajah. Koordinat 0...1, sumbu y ke bawah.

extension StickerDrawings {

    // MARK: Topi

    static func hatParty(_ p: StickerPen) {
        p.shape(p.poly([(0.22, 0.88), (0.78, 0.88), (0.5, 0.12)]), SP.purple)
        p.stroke(p.polyline([(0.37, 0.6), (0.63, 0.6)]), SP.yellow, 0.045)
        p.stroke(p.polyline([(0.3, 0.75), (0.7, 0.75)]), SP.pink, 0.045)
        p.shape(p.circle(0.5, 0.12, 0.075), SP.yellow)
        p.shape(p.rrect(0.16, 0.85, 0.68, 0.07, 0.03), SP.yellow)
    }

    static func hatCowboy(_ p: StickerPen) {
        let crown = UIColor(red: 0.68, green: 0.45, blue: 0.27, alpha: 1)
        p.shape(p.ellipse(0.5, 0.7, 0.47, 0.15), SP.brown)
        let b = p.builder()
        b.move(0.27, 0.68)
        b.curve(0.24, 0.42, 0.3, 0.18, 0.42, 0.2)
        b.quad(0.5, 0.34, 0.58, 0.2)
        b.curve(0.7, 0.18, 0.76, 0.42, 0.73, 0.68)
        b.close()
        p.shape(b.cgPath, crown)
        p.stroke(p.polyline([(0.27, 0.6), (0.73, 0.6)]), SP.red, 0.06)
    }

    static func hatSanta(_ p: StickerPen) {
        let b = p.builder()
        b.move(0.14, 0.76)
        b.curve(0.18, 0.3, 0.5, 0.1, 0.8, 0.26)
        b.curve(0.84, 0.42, 0.84, 0.6, 0.88, 0.76)
        b.close()
        p.shape(b.cgPath, SP.red)
        p.shape(p.rrect(0.08, 0.72, 0.84, 0.15, 0.07), SP.white)
        p.shape(p.circle(0.82, 0.24, 0.085), SP.white)
    }

    static func hatWitch(_ p: StickerPen) {
        p.shape(p.ellipse(0.5, 0.8, 0.46, 0.1), SP.charcoal)
        let b = p.builder()
        b.move(0.28, 0.8)
        b.curve(0.34, 0.6, 0.44, 0.4, 0.5, 0.26)
        b.curve(0.54, 0.18, 0.62, 0.12, 0.74, 0.14)
        b.curve(0.64, 0.3, 0.66, 0.55, 0.72, 0.8)
        b.close()
        p.shape(b.cgPath, SP.charcoal)
        p.shape(p.rrect(0.3, 0.64, 0.4, 0.1, 0.02), SP.purple)
        p.shape(p.rrect(0.45, 0.63, 0.1, 0.12, 0.015), SP.yellow)
    }

    static func hatCrown(_ p: StickerPen) {
        let outline: [(Double, Double)] = [(0.12, 0.8), (0.12, 0.3), (0.31, 0.52), (0.5, 0.2),
                                            (0.69, 0.52), (0.88, 0.3), (0.88, 0.8)]
        p.shape(p.poly(outline), SP.yellow)
        p.shape(p.rrect(0.12, 0.7, 0.76, 0.11, 0.02), SP.gold)
        p.shape(p.circle(0.12, 0.28, 0.045), SP.red, 0.02)
        p.shape(p.circle(0.5, 0.18, 0.045), SP.red, 0.02)
        p.shape(p.circle(0.88, 0.28, 0.045), SP.red, 0.02)
        p.shape(p.circle(0.5, 0.56, 0.05), SP.red, 0.02)
        p.shape(p.circle(0.3, 0.62, 0.04), SP.blue, 0.02)
        p.shape(p.circle(0.7, 0.62, 0.04), SP.green, 0.02)
    }

    static func hatBeanie(_ p: StickerPen) {
        let b = p.builder()
        b.move(0.14, 0.68)
        b.curve(0.14, 0.2, 0.86, 0.2, 0.86, 0.68)
        b.close()
        p.shape(b.cgPath, SP.blue)
        for i in 0..<5 {
            let x = 0.3 + 0.1 * Double(i)
            p.line(x, 0.44, x, 0.62, SP.navy, 0.014)
        }
        p.shape(p.rrect(0.1, 0.64, 0.8, 0.18, 0.05), SP.teal)
        p.shape(p.circle(0.5, 0.2, 0.09), SP.white)
    }

    static func hatTop(_ p: StickerPen) {
        p.shape(p.ellipse(0.5, 0.76, 0.42, 0.09), SP.charcoal)
        p.shape(p.rrect(0.3, 0.14, 0.4, 0.62, 0.03), SP.charcoal)
        p.shape(p.rrect(0.3, 0.58, 0.4, 0.1, 0.01), SP.red)
        p.line(0.36, 0.2, 0.36, 0.54, SP.gray, 0.02)
    }

    static func hatStraw(_ p: StickerPen) {
        let straw = UIColor(red: 0.96, green: 0.82, blue: 0.48, alpha: 1)
        p.shape(p.ellipse(0.5, 0.7, 0.47, 0.16), straw)
        let b = p.builder()
        b.move(0.27, 0.68)
        b.curve(0.27, 0.18, 0.73, 0.18, 0.73, 0.68)
        b.close()
        p.shape(b.cgPath, straw)
        p.shape(p.rrect(0.27, 0.55, 0.46, 0.1, 0.02), SP.red)
        p.line(0.15, 0.76, 0.85, 0.76, SP.gold, 0.012)
        p.line(0.25, 0.82, 0.75, 0.82, SP.gold, 0.012)
    }

    // MARK: Kacamata

    static func glRound(_ p: StickerPen) {
        let lens = SP.sky.withAlphaComponent(0.4)
        let left = p.circle(0.28, 0.5, 0.2)
        let right = p.circle(0.72, 0.5, 0.2)
        p.fill(left, lens)
        p.fill(right, lens)
        p.stroke(left, SP.ink, 0.045)
        p.stroke(right, SP.ink, 0.045)
        let bridge = p.builder()
        bridge.move(0.48, 0.46)
        bridge.quad(0.5, 0.4, 0.52, 0.46)
        p.stroke(bridge.cgPath, SP.ink, 0.04)
        p.line(0.08, 0.44, 0.02, 0.36, SP.ink, 0.04)
        p.line(0.92, 0.44, 0.98, 0.36, SP.ink, 0.04)
        p.stroke(p.arc(0.28, 0.5, 0.13, 200, 250), SP.white, 0.025)
        p.stroke(p.arc(0.72, 0.5, 0.13, 200, 250), SP.white, 0.025)
    }

    static func glSun(_ p: StickerPen) {
        let dark = UIColor(red: 0.08, green: 0.08, blue: 0.12, alpha: 1)
        p.line(0.06, 0.4, 0.02, 0.34, SP.ink, 0.04)
        p.line(0.94, 0.4, 0.98, 0.34, SP.ink, 0.04)
        p.shape(p.rrect(0.07, 0.36, 0.39, 0.32, 0.12), dark)
        p.shape(p.rrect(0.54, 0.36, 0.39, 0.32, 0.12), dark)
        p.stroke(p.polyline([(0.46, 0.42), (0.5, 0.4), (0.54, 0.42)]), SP.ink, 0.045)
        let shine = SP.white.withAlphaComponent(0.55)
        p.line(0.15, 0.6, 0.27, 0.43, shine, 0.025)
        p.line(0.62, 0.6, 0.74, 0.43, shine, 0.025)
    }

    static func glSquare(_ p: StickerPen) {
        let lens = SP.sky.withAlphaComponent(0.35)
        let left = p.rrect(0.07, 0.34, 0.38, 0.3, 0.05)
        let right = p.rrect(0.55, 0.34, 0.38, 0.3, 0.05)
        p.fill(left, lens)
        p.fill(right, lens)
        p.stroke(left, SP.orange, 0.055)
        p.stroke(right, SP.orange, 0.055)
        p.line(0.45, 0.42, 0.55, 0.42, SP.orange, 0.05)
        p.line(0.07, 0.4, 0.02, 0.35, SP.orange, 0.045)
        p.line(0.93, 0.4, 0.98, 0.35, SP.orange, 0.045)
    }

    static func glHeart(_ p: StickerPen) {
        p.shape(p.heart(0.04, 0.3, 0.44), SP.pink)
        p.shape(p.heart(0.52, 0.3, 0.44), SP.pink)
        p.line(0.46, 0.42, 0.54, 0.42, SP.ink, 0.04)
        let shine = SP.white.withAlphaComponent(0.6)
        p.line(0.12, 0.42, 0.16, 0.38, shine, 0.025)
        p.line(0.6, 0.42, 0.64, 0.38, shine, 0.025)
    }

    static func glStar(_ p: StickerPen) {
        p.shape(p.star(0.27, 0.5, 0.26, 0.11, 5, -90), SP.yellow)
        p.shape(p.star(0.73, 0.5, 0.26, 0.11, 5, -90), SP.yellow)
    }

    static func glAviator(_ p: StickerPen) {
        let lens = UIColor(red: 0.25, green: 0.45, blue: 0.40, alpha: 0.75)
        let lb = p.builder()
        lb.move(0.08, 0.36)
        lb.curve(0.22, 0.32, 0.4, 0.33, 0.47, 0.4)
        lb.curve(0.5, 0.6, 0.36, 0.76, 0.24, 0.7)
        lb.curve(0.12, 0.64, 0.06, 0.5, 0.08, 0.36)
        lb.close()
        let left = lb.cgPath
        let right = p.mirroredX(left)
        p.fill(left, lens)
        p.fill(right, lens)
        p.stroke(left, SP.gold, 0.04)
        p.stroke(right, SP.gold, 0.04)
        p.line(0.47, 0.4, 0.53, 0.4, SP.gold, 0.035)
        p.line(0.08, 0.36, 0.02, 0.32, SP.gold, 0.035)
        p.line(0.92, 0.36, 0.98, 0.32, SP.gold, 0.035)
    }

    static func glMonocle(_ p: StickerPen) {
        let ring = p.circle(0.46, 0.42, 0.28)
        p.fill(ring, SP.sky.withAlphaComponent(0.35))
        p.stroke(ring, SP.ink, 0.075)
        p.stroke(ring, SP.gold, 0.045)
        p.stroke(p.arc(0.46, 0.42, 0.18, 200, 255), SP.white, 0.03)
        let chain = p.builder()
        chain.move(0.7, 0.62)
        chain.curve(0.84, 0.7, 0.78, 0.84, 0.86, 0.94)
        p.stroke(chain.cgPath, SP.gold, 0.025)
    }

    static func gl3D(_ p: StickerPen) {
        p.shape(p.rrect(0.04, 0.3, 0.92, 0.4, 0.04), SP.white)
        let red = SP.red.withAlphaComponent(0.85)
        let blue = SP.blue.withAlphaComponent(0.85)
        p.shape(p.rrect(0.1, 0.36, 0.33, 0.28, 0.03), red, 0.02)
        p.shape(p.rrect(0.57, 0.36, 0.33, 0.28, 0.03), blue, 0.02)
    }

    // MARK: Wajah

    static func msCurly(_ p: StickerPen) {
        let color = SP.darkBrown
        p.fill(p.rotatedEllipse(0.31, 0.54, 0.22, 0.085, 14), color)
        p.fill(p.rotatedEllipse(0.69, 0.54, 0.22, 0.085, -14), color)
        p.fill(p.ellipse(0.5, 0.52, 0.09, 0.075), color)
        p.fill(p.circle(0.1, 0.43, 0.05), color)
        p.fill(p.circle(0.9, 0.43, 0.05), color)
    }

    static func msThick(_ p: StickerPen) {
        let b = p.builder()
        b.move(0.08, 0.6)
        b.curve(0.18, 0.36, 0.42, 0.32, 0.5, 0.46)
        b.curve(0.58, 0.32, 0.82, 0.36, 0.92, 0.6)
        b.curve(0.76, 0.52, 0.62, 0.64, 0.5, 0.58)
        b.curve(0.38, 0.64, 0.24, 0.52, 0.08, 0.6)
        b.close()
        p.fill(b.cgPath, SP.darkBrown)
        p.stroke(b.cgPath, SP.ink, 0.02)
    }

    static func msThin(_ p: StickerPen) {
        let b = p.builder()
        b.move(0.1, 0.44)
        b.curve(0.24, 0.58, 0.42, 0.46, 0.5, 0.5)
        b.curve(0.58, 0.46, 0.76, 0.58, 0.9, 0.44)
        p.stroke(b.cgPath, SP.darkBrown, 0.055)
    }

    static func beard(_ p: StickerPen) {
        let b = p.builder()
        b.move(0.1, 0.16)
        b.curve(0.06, 0.62, 0.28, 0.94, 0.5, 0.94)
        b.curve(0.72, 0.94, 0.94, 0.62, 0.9, 0.16)
        b.curve(0.82, 0.4, 0.7, 0.46, 0.5, 0.46)
        b.curve(0.3, 0.46, 0.18, 0.4, 0.1, 0.16)
        b.close()
        p.shape(b.cgPath, SP.brown)
        p.fill(p.ellipse(0.5, 0.6, 0.1, 0.045), SP.darkRed)
    }

    static func noseClown(_ p: StickerPen) {
        p.shape(p.circle(0.5, 0.5, 0.32), SP.red)
        p.fill(p.rotatedEllipse(0.4, 0.38, 0.09, 0.05, -35), SP.white.withAlphaComponent(0.7))
    }

    static func lips(_ p: StickerPen) {
        let upper = p.builder()
        upper.move(0.08, 0.5)
        upper.curve(0.25, 0.3, 0.4, 0.3, 0.5, 0.4)
        upper.curve(0.6, 0.3, 0.75, 0.3, 0.92, 0.5)
        upper.curve(0.75, 0.55, 0.25, 0.55, 0.08, 0.5)
        upper.close()
        let lower = p.builder()
        lower.move(0.08, 0.5)
        lower.curve(0.25, 0.55, 0.75, 0.55, 0.92, 0.5)
        lower.curve(0.8, 0.78, 0.2, 0.78, 0.08, 0.5)
        lower.close()
        p.shape(lower.cgPath, SP.pink, 0.025)
        p.shape(upper.cgPath, SP.red, 0.025)
        p.fill(p.ellipse(0.5, 0.62, 0.12, 0.03), SP.white.withAlphaComponent(0.55))
    }

    static func eyesGoogly(_ p: StickerPen) {
        p.shape(p.circle(0.3, 0.52, 0.22), SP.white)
        p.shape(p.circle(0.72, 0.46, 0.19), SP.white)
        p.fill(p.circle(0.35, 0.58, 0.09), SP.ink)
        p.fill(p.circle(0.7, 0.5, 0.08), SP.ink)
        p.fill(p.circle(0.32, 0.54, 0.025), SP.white)
        p.fill(p.circle(0.68, 0.47, 0.022), SP.white)
    }

    static func eyebrows(_ p: StickerPen) {
        p.line(0.08, 0.36, 0.42, 0.58, SP.darkBrown, 0.11)
        p.line(0.92, 0.36, 0.58, 0.58, SP.darkBrown, 0.11)
    }
}
