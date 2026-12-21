import UIKit
import CoreGraphics

// Stiker kategori Cinta, Bintang & Langit, dan Panah & Tanda.

extension StickerDrawings {

    // MARK: Cinta

    static func hrRed(_ p: StickerPen) {
        p.shape(p.heart(0.04, 0.13, 0.92), SP.red)
        p.fill(p.rotatedEllipse(0.28, 0.32, 0.08, 0.05, -40), SP.white.withAlphaComponent(0.6))
    }

    static func hrBroken(_ p: StickerPen) {
        p.shape(p.heart(0.04, 0.13, 0.92), SP.red)
        let crack: [(Double, Double)] = [(0.52, 0.18), (0.44, 0.36), (0.58, 0.48), (0.46, 0.62), (0.56, 0.74), (0.5, 0.86)]
        p.stroke(p.polyline(crack), SP.ink, 0.035)
    }

    static func hrArrow(_ p: StickerPen) {
        p.shape(p.heart(0.08, 0.2, 0.84), SP.pink)
        p.line(0.1, 0.9, 0.86, 0.14, SP.brown, 0.04)
        p.shape(p.arrowHead(0.78, 0.22, 0.74, -0.74, 0.16), SP.gray, 0.02)
        p.shape(p.poly([(0.1, 0.9), (0.02, 0.88), (0.08, 0.8)]), SP.red, 0.015)
        p.shape(p.poly([(0.1, 0.9), (0.12, 0.98), (0.2, 0.92)]), SP.red, 0.015)
    }

    static func hrOutline(_ p: StickerPen) {
        let path = p.heart(0.1, 0.16, 0.8)
        p.stroke(path, SP.ink, 0.105)
        p.stroke(path, SP.pink, 0.065)
    }

    static func hrTwo(_ p: StickerPen) {
        p.shape(p.heart(0.04, 0.3, 0.62), SP.red)
        p.shape(p.heart(0.46, 0.1, 0.46), SP.pink)
    }

    static func hrLetter(_ p: StickerPen) {
        p.shape(p.rrect(0.07, 0.24, 0.86, 0.56, 0.04), SP.cream)
        p.stroke(p.polyline([(0.08, 0.27), (0.5, 0.6), (0.92, 0.27)]), SP.ink, 0.03)
        p.shape(p.heart(0.4, 0.5, 0.2), SP.red, 0.02)
    }

    static func hrRing(_ p: StickerPen) {
        let band = p.circle(0.5, 0.64, 0.24)
        p.stroke(band, SP.ink, 0.1)
        p.stroke(band, SP.gold, 0.06)
        p.shape(p.poly([(0.5, 0.08), (0.66, 0.24), (0.5, 0.4), (0.34, 0.24)]), SP.sky)
        p.line(0.34, 0.24, 0.66, 0.24, SP.white, 0.015)
        p.line(0.5, 0.08, 0.5, 0.4, SP.white, 0.015)
    }

    static func hrRose(_ p: StickerPen) {
        p.line(0.5, 0.55, 0.5, 0.95, SP.darkGreen, 0.05)
        p.shape(p.rotatedEllipse(0.36, 0.78, 0.12, 0.05, 30), SP.green, 0.02)
        p.shape(p.rotatedEllipse(0.64, 0.68, 0.12, 0.05, -30), SP.green, 0.02)
        p.shape(p.circle(0.5, 0.34, 0.24), SP.red)
        p.stroke(p.arc(0.5, 0.34, 0.15, 40, 330), SP.darkRed, 0.03)
        p.stroke(p.arc(0.5, 0.34, 0.08, 140, 430), SP.darkRed, 0.03)
    }

    // MARK: Bintang dan langit

    static func stFive(_ p: StickerPen) {
        p.shape(p.star(0.5, 0.54, 0.44, 0.19, 5, -90), SP.yellow)
        p.line(0.47, 0.28, 0.5, 0.18, SP.white.withAlphaComponent(0.7), 0.03)
    }

    static func stRound(_ p: StickerPen) {
        let s = p.star(0.5, 0.54, 0.4, 0.2, 5, -90)
        p.stroke(s, SP.ink, 0.13)
        p.stroke(s, SP.orange, 0.09)
        p.fill(s, SP.orange)
    }

    static func stSparkle(_ p: StickerPen) {
        p.shape(p.star(0.46, 0.54, 0.4, 0.09, 4, -90), SP.yellow)
        p.shape(p.star(0.8, 0.2, 0.13, 0.03, 4, -90), SP.white, 0.02)
        p.shape(p.star(0.16, 0.84, 0.1, 0.025, 4, -90), SP.white, 0.02)
    }

    static func stBolt(_ p: StickerPen) {
        let outline: [(Double, Double)] = [(0.58, 0.06), (0.22, 0.54), (0.46, 0.54),
                                            (0.38, 0.94), (0.78, 0.4), (0.54, 0.4)]
        p.shape(p.poly(outline), SP.yellow)
    }

    static func skMoon(_ p: StickerPen) {
        let a = p.circle(0.5, 0.5, 0.4)
        let b = p.circle(0.65, 0.4, 0.33)
        p.crescent(a, b, SP.yellow)
        p.shape(p.star(0.74, 0.3, 0.09, 0.04, 5, -90), SP.white, 0.02)
    }

    static func skSun(_ p: StickerPen) {
        for i in 0..<12 {
            let angle = Double(i) * 30.0 * Double.pi / 180.0
            let x1 = 0.5 + 0.3 * cos(angle)
            let y1 = 0.5 + 0.3 * sin(angle)
            let x2 = 0.5 + 0.44 * cos(angle)
            let y2 = 0.5 + 0.44 * sin(angle)
            p.line(x1, y1, x2, y2, SP.orange, 0.055)
        }
        p.shape(p.circle(0.5, 0.5, 0.24), SP.yellow)
    }

    static func skCloud(_ p: StickerPen) {
        let parts: [CGPath] = [
            p.circle(0.3, 0.6, 0.17),
            p.circle(0.48, 0.46, 0.22),
            p.circle(0.7, 0.58, 0.19),
            p.rrect(0.18, 0.56, 0.64, 0.26, 0.13)
        ]
        p.union(parts, SP.white, 0.03)
    }

    static func skRainbow(_ p: StickerPen) {
        let colors: [UIColor] = [SP.red, SP.orange, SP.yellow, SP.green, SP.blue]
        let radii: [Double] = [0.42, 0.35, 0.28, 0.21, 0.14]
        p.strokeButt(p.arc(0.5, 0.8, 0.28, 180, 360), SP.ink, 0.4)
        for i in 0..<5 {
            p.strokeButt(p.arc(0.5, 0.8, radii[i], 180, 360), colors[i], 0.07)
        }
        let leftCloud: [CGPath] = [p.circle(0.1, 0.84, 0.08), p.circle(0.2, 0.86, 0.075), p.circle(0.3, 0.85, 0.07)]
        let rightCloud: [CGPath] = [p.circle(0.9, 0.84, 0.08), p.circle(0.8, 0.86, 0.075), p.circle(0.7, 0.85, 0.07)]
        p.union(leftCloud, SP.white, 0.02)
        p.union(rightCloud, SP.white, 0.02)
    }

    // MARK: Panah dan tanda

    static func arStraight(_ p: StickerPen) {
        let outline: [(Double, Double)] = [(0.06, 0.4), (0.58, 0.4), (0.58, 0.2), (0.94, 0.5),
                                            (0.58, 0.8), (0.58, 0.6), (0.06, 0.6)]
        p.shape(p.poly(outline), SP.red)
    }

    static func arCurve(_ p: StickerPen) {
        let curve = p.arc(0.5, 0.6, 0.32, 195, 330)
        p.stroke(curve, SP.ink, 0.13)
        p.stroke(curve, SP.orange, 0.09)
        p.shape(p.arrowHead(0.777, 0.44, 0.5, 0.866, 0.2), SP.orange, 0.03)
    }

    static func arDouble(_ p: StickerPen) {
        let outline: [(Double, Double)] = [(0.04, 0.5), (0.26, 0.28), (0.26, 0.42), (0.74, 0.42), (0.74, 0.28),
                                            (0.96, 0.5), (0.74, 0.72), (0.74, 0.58), (0.26, 0.58), (0.26, 0.72)]
        p.shape(p.poly(outline), SP.blue)
    }

    static func mkExcl(_ p: StickerPen) {
        p.shape(p.circle(0.5, 0.5, 0.42), SP.red, 0.035)
        p.fill(p.rrect(0.44, 0.2, 0.12, 0.36, 0.06), SP.white)
        p.fill(p.circle(0.5, 0.72, 0.07), SP.white)
    }

    static func mkQuestion(_ p: StickerPen) {
        p.shape(p.circle(0.5, 0.5, 0.42), SP.blue, 0.035)
        p.stroke(p.arc(0.5, 0.38, 0.15, 190, 450), SP.white, 0.08)
        p.line(0.5, 0.53, 0.5, 0.6, SP.white, 0.08)
        p.fill(p.circle(0.5, 0.76, 0.055), SP.white)
    }

    static func mkCheck(_ p: StickerPen) {
        p.shape(p.circle(0.5, 0.5, 0.42), SP.green, 0.035)
        p.stroke(p.polyline([(0.28, 0.52), (0.44, 0.68), (0.74, 0.34)]), SP.white, 0.1)
    }

    static func mkCross(_ p: StickerPen) {
        p.shape(p.circle(0.5, 0.5, 0.42), SP.red, 0.035)
        p.line(0.34, 0.34, 0.66, 0.66, SP.white, 0.1)
        p.line(0.66, 0.34, 0.34, 0.66, SP.white, 0.1)
    }

    static func mkRing(_ p: StickerPen) {
        let outer = p.circle(0.5, 0.5, 0.4)
        p.stroke(outer, SP.ink, 0.095)
        p.stroke(outer, SP.red, 0.06)
        p.stroke(p.circle(0.5, 0.5, 0.27), SP.red.withAlphaComponent(0.55), 0.03)
    }
}
