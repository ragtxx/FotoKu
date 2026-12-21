import UIKit
import CoreGraphics

// Stiker kategori Pesta, Alam, dan Bingkai.

extension StickerDrawings {

    // MARK: Pesta

    static func ptBalloon(_ p: StickerPen) {
        let string = p.builder()
        string.move(0.5, 0.8)
        string.curve(0.4, 0.86, 0.6, 0.9, 0.5, 0.97)
        p.stroke(string.cgPath, SP.ink, 0.015)
        p.shape(p.poly([(0.5, 0.74), (0.44, 0.82), (0.56, 0.82)]), SP.red, 0.02)
        p.shape(p.ellipse(0.5, 0.4, 0.28, 0.34), SP.red)
        p.fill(p.rotatedEllipse(0.38, 0.28, 0.05, 0.09, 25), SP.white.withAlphaComponent(0.55))
    }

    static func ptGift(_ p: StickerPen) {
        p.shape(p.rrect(0.14, 0.44, 0.72, 0.46, 0.03), SP.red)
        p.shape(p.rrect(0.1, 0.32, 0.8, 0.15, 0.03), SP.darkRed)
        p.shape(p.rrect(0.455, 0.32, 0.09, 0.58, 0.01), SP.yellow, 0.02)
        p.shape(p.rotatedEllipse(0.37, 0.22, 0.11, 0.065, -20), SP.yellow, 0.02)
        p.shape(p.rotatedEllipse(0.63, 0.22, 0.11, 0.065, 20), SP.yellow, 0.02)
        p.shape(p.circle(0.5, 0.27, 0.045), SP.gold, 0.02)
    }

    static func ptCake(_ p: StickerPen) {
        p.shape(p.ellipse(0.5, 0.88, 0.42, 0.06), SP.gray, 0.02)
        p.shape(p.rrect(0.18, 0.5, 0.64, 0.36, 0.04), SP.pink)
        p.shape(p.rrect(0.15, 0.44, 0.7, 0.13, 0.065), SP.white)
        for i in 0..<3 {
            let x = 0.34 + 0.16 * Double(i)
            let candle: UIColor = (i == 1) ? SP.yellow : SP.blue
            p.shape(p.rrect(x - 0.025, 0.22, 0.05, 0.22, 0.01), candle, 0.015)
            p.fill(p.ellipse(x, 0.18, 0.028, 0.045), SP.orange)
        }
        p.fill(p.circle(0.3, 0.7, 0.025), SP.white)
        p.fill(p.circle(0.5, 0.74, 0.025), SP.white)
        p.fill(p.circle(0.7, 0.7, 0.025), SP.white)
    }

    static func ptConfetti(_ p: StickerPen) {
        let colors: [UIColor] = [SP.red, SP.yellow, SP.blue, SP.green, SP.pink]
        let items: [(Double, Double, Double, Int)] = [
            (0.15, 0.2, 20, 0), (0.42, 0.1, -30, 1), (0.75, 0.16, 50, 2), (0.9, 0.4, 10, 3),
            (0.28, 0.45, -10, 4), (0.58, 0.38, 70, 0), (0.1, 0.7, 40, 1), (0.4, 0.78, -50, 2),
            (0.7, 0.66, 15, 3), (0.88, 0.88, -25, 4), (0.55, 0.92, 60, 0), (0.24, 0.94, 5, 1)
        ]
        var index = 0
        for item in items {
            let color = colors[item.3 % colors.count]
            if index % 3 == 0 {
                p.fill(p.circle(item.0, item.1, 0.035), color)
            } else {
                p.fill(p.rotatedRect(item.0, item.1, 0.1, 0.045, item.2), color)
            }
            index += 1
        }
    }

    static func ptFirework(_ p: StickerPen) {
        let colors: [UIColor] = [SP.red, SP.yellow, SP.blue, SP.green, SP.pink]
        for i in 0..<12 {
            let angle = Double(i) * 30.0 * Double.pi / 180.0
            let outer: Double = (i % 2 == 0) ? 0.36 : 0.26
            let color = colors[i % colors.count]
            let x1 = 0.5 + 0.1 * cos(angle)
            let y1 = 0.5 + 0.1 * sin(angle)
            let x2 = 0.5 + outer * cos(angle)
            let y2 = 0.5 + outer * sin(angle)
            p.line(x1, y1, x2, y2, color, 0.04)
            let dx = 0.5 + (outer + 0.07) * cos(angle)
            let dy = 0.5 + (outer + 0.07) * sin(angle)
            p.fill(p.circle(dx, dy, 0.035), color)
        }
        p.fill(p.circle(0.5, 0.5, 0.06), SP.yellow)
    }

    static func ptMask(_ p: StickerPen) {
        let b = p.builder()
        b.move(0.08, 0.42)
        b.curve(0.2, 0.28, 0.8, 0.28, 0.92, 0.42)
        b.curve(0.9, 0.62, 0.72, 0.7, 0.62, 0.58)
        b.curve(0.56, 0.52, 0.44, 0.52, 0.38, 0.58)
        b.curve(0.28, 0.7, 0.1, 0.62, 0.08, 0.42)
        b.close()
        let eyeLeft = p.ellipse(0.28, 0.47, 0.09, 0.06)
        let eyeRight = p.ellipse(0.72, 0.47, 0.09, 0.06)
        p.fillEvenOdd([b.cgPath, eyeLeft, eyeRight], SP.purple)
        p.stroke(b.cgPath, SP.ink, 0.03)
        p.stroke(eyeLeft, SP.ink, 0.02)
        p.stroke(eyeRight, SP.ink, 0.02)
        p.shape(p.star(0.5, 0.38, 0.06, 0.025, 5, -90), SP.yellow, 0.012)
        p.shape(p.rotatedEllipse(0.9, 0.3, 0.12, 0.04, -50), SP.pink, 0.015)
    }

    static func ptBowtie(_ p: StickerPen) {
        p.shape(p.poly([(0.5, 0.5), (0.06, 0.24), (0.06, 0.76)]), SP.red)
        p.shape(p.poly([(0.5, 0.5), (0.94, 0.24), (0.94, 0.76)]), SP.red)
        p.shape(p.rrect(0.42, 0.38, 0.16, 0.24, 0.04), SP.darkRed)
        let dots: [(Double, Double)] = [(0.18, 0.42), (0.18, 0.58), (0.3, 0.5), (0.82, 0.42), (0.82, 0.58), (0.7, 0.5)]
        for d in dots {
            p.fill(p.circle(d.0, d.1, 0.022), SP.white)
        }
    }

    static func ptTrophy(_ p: StickerPen) {
        let handle = p.builder()
        handle.move(0.28, 0.22)
        handle.curve(0.06, 0.2, 0.08, 0.52, 0.32, 0.5)
        let leftHandle = handle.cgPath
        let rightHandle = p.mirroredX(leftHandle)
        p.stroke(leftHandle, SP.ink, 0.075)
        p.stroke(rightHandle, SP.ink, 0.075)
        p.stroke(leftHandle, SP.gold, 0.04)
        p.stroke(rightHandle, SP.gold, 0.04)
        p.shape(p.rrect(0.44, 0.6, 0.12, 0.17, 0.01), SP.gold, 0.02)
        p.shape(p.rrect(0.3, 0.76, 0.4, 0.11, 0.02), SP.brown, 0.025)
        let cup = p.builder()
        cup.move(0.27, 0.14)
        cup.line(0.73, 0.14)
        cup.curve(0.74, 0.5, 0.62, 0.64, 0.5, 0.64)
        cup.curve(0.38, 0.64, 0.26, 0.5, 0.27, 0.14)
        cup.close()
        p.shape(cup.cgPath, SP.yellow)
        p.shape(p.star(0.5, 0.36, 0.09, 0.04, 5, -90), SP.white, 0.012)
    }

    // MARK: Alam

    static func ntLeaf(_ p: StickerPen) {
        let b = p.builder()
        b.move(0.5, 0.94)
        b.curve(0.08, 0.72, 0.1, 0.26, 0.5, 0.06)
        b.curve(0.9, 0.26, 0.92, 0.72, 0.5, 0.94)
        b.close()
        p.shape(b.cgPath, SP.green)
        p.line(0.5, 0.94, 0.5, 0.2, SP.darkGreen, 0.025)
        p.line(0.5, 0.7, 0.32, 0.56, SP.darkGreen, 0.02)
        p.line(0.5, 0.7, 0.68, 0.56, SP.darkGreen, 0.02)
        p.line(0.5, 0.5, 0.34, 0.38, SP.darkGreen, 0.02)
        p.line(0.5, 0.5, 0.66, 0.38, SP.darkGreen, 0.02)
    }

    static func ntFlower(_ p: StickerPen) {
        for i in 0..<6 {
            let deg = Double(i) * 60.0
            let rad = deg * Double.pi / 180.0
            let cx = 0.5 + 0.22 * cos(rad)
            let cy = 0.5 + 0.22 * sin(rad)
            p.shape(p.rotatedEllipse(cx, cy, 0.15, 0.1, deg), SP.pink, 0.02)
        }
        p.shape(p.circle(0.5, 0.5, 0.12), SP.yellow, 0.025)
    }

    static func ntTree(_ p: StickerPen) {
        p.shape(p.rrect(0.44, 0.58, 0.12, 0.32, 0.02), SP.brown)
        let crown: [CGPath] = [p.circle(0.5, 0.32, 0.22), p.circle(0.33, 0.5, 0.19), p.circle(0.67, 0.5, 0.19)]
        p.union(crown, SP.green, 0.025)
    }

    static func ntDrop(_ p: StickerPen) {
        let b = p.builder()
        b.move(0.5, 0.06)
        b.curve(0.5, 0.06, 0.14, 0.5, 0.18, 0.68)
        b.curve(0.22, 0.9, 0.78, 0.9, 0.82, 0.68)
        b.curve(0.86, 0.5, 0.5, 0.06, 0.5, 0.06)
        b.close()
        p.shape(b.cgPath, SP.blue)
        p.fill(p.rotatedEllipse(0.36, 0.66, 0.04, 0.09, 20), SP.white.withAlphaComponent(0.6))
    }

    static func ntFlame(_ p: StickerPen) {
        let outer = p.builder()
        outer.move(0.5, 0.06)
        outer.curve(0.62, 0.28, 0.86, 0.4, 0.82, 0.66)
        outer.curve(0.8, 0.86, 0.62, 0.94, 0.5, 0.94)
        outer.curve(0.36, 0.94, 0.18, 0.86, 0.18, 0.66)
        outer.curve(0.16, 0.5, 0.3, 0.42, 0.34, 0.28)
        outer.curve(0.4, 0.36, 0.44, 0.3, 0.5, 0.06)
        outer.close()
        p.shape(outer.cgPath, SP.orange)
        let inner = p.builder()
        inner.move(0.5, 0.45)
        inner.curve(0.58, 0.58, 0.66, 0.64, 0.64, 0.76)
        inner.curve(0.62, 0.86, 0.54, 0.9, 0.5, 0.9)
        inner.curve(0.44, 0.9, 0.36, 0.86, 0.36, 0.76)
        inner.curve(0.35, 0.64, 0.44, 0.58, 0.5, 0.45)
        inner.close()
        p.fill(inner.cgPath, SP.yellow)
    }

    static func ntSnow(_ p: StickerPen) {
        var segments: [(Double, Double, Double, Double)] = []
        for i in 0..<6 {
            let rad = Double(i) * 60.0 * Double.pi / 180.0
            let dx = cos(rad)
            let dy = sin(rad)
            segments.append((0.5, 0.5, 0.5 + 0.42 * dx, 0.5 + 0.42 * dy))
            let bx = 0.5 + 0.26 * dx
            let by = 0.5 + 0.26 * dy
            let signs: [Double] = [-1.0, 1.0]
            for sign in signs {
                let a2 = rad + sign * 0.8
                segments.append((bx, by, bx + 0.12 * cos(a2), by + 0.12 * sin(a2)))
            }
        }
        for s in segments {
            p.line(s.0, s.1, s.2, s.3, SP.ink, 0.085)
        }
        for s in segments {
            p.line(s.0, s.1, s.2, s.3, SP.sky, 0.05)
        }
    }

    static func ntMountain(_ p: StickerPen) {
        let big = UIColor(red: 0.45, green: 0.52, blue: 0.68, alpha: 1)
        let small = UIColor(red: 0.30, green: 0.62, blue: 0.58, alpha: 1)
        p.shape(p.poly([(0.05, 0.86), (0.42, 0.22), (0.8, 0.86)]), big)
        p.shape(p.poly([(0.5, 0.86), (0.72, 0.46), (0.96, 0.86)]), small)
        let cap: [(Double, Double)] = [(0.42, 0.22), (0.31, 0.43), (0.38, 0.38), (0.43, 0.45), (0.5, 0.38), (0.54, 0.44)]
        p.fill(p.poly(cap), SP.white)
    }

    static func ntPaw(_ p: StickerPen) {
        let c = SP.darkBrown
        p.fill(p.ellipse(0.5, 0.66, 0.24, 0.2), c)
        p.fill(p.rotatedEllipse(0.2, 0.44, 0.07, 0.1, -25), c)
        p.fill(p.rotatedEllipse(0.38, 0.26, 0.07, 0.1, -8), c)
        p.fill(p.rotatedEllipse(0.62, 0.26, 0.07, 0.1, 8), c)
        p.fill(p.rotatedEllipse(0.8, 0.44, 0.07, 0.1, 25), c)
    }

    // MARK: Bingkai

    static func frRibbon(_ p: StickerPen) {
        p.shape(p.poly([(0.02, 0.4), (0.22, 0.4), (0.22, 0.76), (0.02, 0.76), (0.1, 0.58)]), SP.darkRed)
        p.shape(p.poly([(0.98, 0.4), (0.78, 0.4), (0.78, 0.76), (0.98, 0.76), (0.9, 0.58)]), SP.darkRed)
        p.shape(p.rrect(0.14, 0.3, 0.72, 0.4, 0.02), SP.red)
        let stitch = SP.white.withAlphaComponent(0.55)
        p.line(0.2, 0.36, 0.8, 0.36, stitch, 0.012)
        p.line(0.2, 0.64, 0.8, 0.64, stitch, 0.012)
    }

    static func frTape(_ p: StickerPen) {
        let shape = p.rotatedRect(0.5, 0.5, 0.86, 0.3, -8)
        p.fill(shape, UIColor(red: 1.0, green: 0.92, blue: 0.55, alpha: 0.82))
        p.stroke(shape, UIColor(red: 0.9, green: 0.78, blue: 0.3, alpha: 0.9), 0.012)
    }

    static func frTag(_ p: StickerPen) {
        p.shape(p.poly([(0.1, 0.5), (0.3, 0.2), (0.92, 0.2), (0.92, 0.8), (0.3, 0.8)]), SP.yellow)
        p.shape(p.circle(0.28, 0.5, 0.05), SP.white, 0.02)
        p.line(0.45, 0.38, 0.8, 0.38, SP.gold, 0.02)
        p.line(0.45, 0.5, 0.8, 0.5, SP.gold, 0.02)
        p.line(0.45, 0.62, 0.7, 0.62, SP.gold, 0.02)
    }

    static func frCorners(_ p: StickerPen) {
        let topLeft: [(Double, Double)] = [(0.08, 0.3), (0.08, 0.08), (0.3, 0.08)]
        let topRight: [(Double, Double)] = [(0.7, 0.08), (0.92, 0.08), (0.92, 0.3)]
        let bottomLeft: [(Double, Double)] = [(0.08, 0.7), (0.08, 0.92), (0.3, 0.92)]
        let bottomRight: [(Double, Double)] = [(0.7, 0.92), (0.92, 0.92), (0.92, 0.7)]
        let corners: [[(Double, Double)]] = [topLeft, topRight, bottomLeft, bottomRight]
        for c in corners {
            p.stroke(p.polyline(c), SP.ink, 0.11)
        }
        for c in corners {
            p.stroke(p.polyline(c), SP.white, 0.07)
        }
    }
}
