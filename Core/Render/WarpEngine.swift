import CoreImage
import CoreGraphics
import Foundation

/// Titik pada medan warp. Satuan: lebar gambar (jarak yang sama ke segala arah), y ke bawah.
struct WarpPoint {
    var x: Double
    var y: Double
}

/// Medan pergeseran pada grid kasar. Nilai di tiap simpul = berapa jauh piksel hasil mengambil warnanya
/// dari tempat lain: hasil(q) = sumber(q - medan(q)). Satuan: lebar gambar.
struct WarpField {
    let gw: Int
    let gh: Int
    /// tinggi / lebar gambar.
    let aspect: Double
    var fx: [Double]
    var fy: [Double]

    init(width: Int, height: Int) {
        let longest = max(width, height, 1)
        let scale = min(1.0, Double(WarpEngine.maxGridSide) / Double(longest))
        let w = max(2, Int((Double(width) * scale).rounded()))
        let h = max(2, Int((Double(height) * scale).rounded()))
        gw = w
        gh = h
        aspect = Double(height) / Double(max(width, 1))
        fx = [Double](repeating: 0.0, count: w * h)
        fy = [Double](repeating: 0.0, count: w * h)
    }

    /// Pusat simpul (i, j), satuan lebar gambar.
    func nodeX(_ i: Int) -> Double {
        return (Double(i) + 0.5) / Double(gw)
    }

    func nodeY(_ j: Int) -> Double {
        return (Double(j) + 0.5) / Double(gh) * aspect
    }

    /// Nilai medan (interpolasi bilinear) pada koordinat grid (gx, gy); di luar grid nilai tepi dipakai.
    func sample(_ values: [Double], _ gxIn: Double, _ gyIn: Double) -> Double {
        let gx = min(max(gxIn, 0.0), Double(gw - 1))
        let gy = min(max(gyIn, 0.0), Double(gh - 1))
        let i0 = Int(gx)
        let j0 = Int(gy)
        let i1 = min(i0 + 1, gw - 1)
        let j1 = min(j0 + 1, gh - 1)
        let tx = gx - Double(i0)
        let ty = gy - Double(j0)
        let a = values[j0 * gw + i0]
        let b = values[j0 * gw + i1]
        let c = values[j1 * gw + i0]
        let d = values[j1 * gw + i1]
        let top = a * (1.0 - tx) + b * tx
        let bottom = c * (1.0 - tx) + d * tx
        return top * (1.0 - ty) + bottom * ty
    }

    /// Satu "cap" kuas di (cx, cy) berjari-jari `radius` (satuan lebar gambar).
    /// dorong: isi (moveX, moveY) = gerakan cap ini. kembang/kempis: `amount` = kekuatan per cap.
    /// Pergeseran cap digabung dengan medan lama secara tepat: F'(q) = D(q) + F(q - D(q)),
    /// sehingga bagian foto yang sudah bergeser ikut terbawa oleh cap berikutnya.
    mutating func dab(mode: WarpMode, cx: Double, cy: Double, radius: Double,
                      moveX: Double, moveY: Double, amount: Double) {
        if radius <= 0.0 || !cx.isFinite || !cy.isFinite || !radius.isFinite { return }
        let gwD = Double(gw)
        let ghD = Double(gh)
        let i0 = max(0, Int(((cx - radius) * gwD - 0.5).rounded(FloatingPointRoundingRule.down)))
        let i1 = min(gw - 1, Int(((cx + radius) * gwD - 0.5).rounded(FloatingPointRoundingRule.up)))
        let j0 = max(0, Int(((cy - radius) / aspect * ghD - 0.5).rounded(FloatingPointRoundingRule.down)))
        let j1 = min(gh - 1, Int(((cy + radius) / aspect * ghD - 0.5).rounded(FloatingPointRoundingRule.up)))
        if i1 < i0 || j1 < j0 { return }

        let r2 = radius * radius
        let nw = i1 - i0 + 1
        let nh = j1 - j0 + 1
        var newX = [Double](repeating: 0.0, count: nw * nh)
        var newY = [Double](repeating: 0.0, count: nw * nh)
        var touched = [Bool](repeating: false, count: nw * nh)

        for j in j0...j1 {
            let py = nodeY(j)
            for i in i0...i1 {
                let px = nodeX(i)
                let ddx = px - cx
                let ddy = py - cy
                let d2 = ddx * ddx + ddy * ddy
                if d2 >= r2 { continue }
                let t = 1.0 - d2 / r2
                let w = t * t
                var dx = 0.0
                var dy = 0.0
                switch mode {
                case WarpMode.push:
                    dx = moveX * w
                    dy = moveY * w
                case WarpMode.grow:
                    dx = amount * ddx * w
                    dy = amount * ddy * w
                case WarpMode.shrink:
                    dx = -amount * ddx * w
                    dy = -amount * ddy * w
                }
                let gx = (px - dx) * gwD - 0.5
                let gy = (py - dy) / aspect * ghD - 0.5
                let k = (j - j0) * nw + (i - i0)
                newX[k] = dx + sample(fx, gx, gy)
                newY[k] = dy + sample(fy, gx, gy)
                touched[k] = true
            }
        }
        for j in j0...j1 {
            for i in i0...i1 {
                let k = (j - j0) * nw + (i - i0)
                if touched[k] {
                    fx[j * gw + i] = newX[k]
                    fy[j * gw + i] = newY[k]
                }
            }
        }
    }
}

/// Warp (dorong, kembang, kempis) yang dihitung di CPU.
///
/// CIDisplacementDistortion tidak dipakai: filter itu menggeser piksel menurut *selisih* nilai abu-abu
/// tetangganya (turunan peta tinggi), jadi tidak bisa menyatakan vektor dorong bebas ke arah seretan jari.
/// Di sini medan pergeseran dibuat sendiri pada grid kasar (maksimum 256 simpul pada sisi terpanjang),
/// lalu piksel dipetakan ulang dengan interpolasi bilinear. Hanya kotak yang terkena yang dihitung.
enum WarpEngine {

    static let maxGridSide = 256
    /// Batas jumlah cap kuas per coretan (menjaga waktu hitung coretan yang sangat panjang).
    static let maxDabsPerStroke = 3000
    /// Jarak antar-cap = jari-jari / nilai ini.
    static let dabsPerRadius = 6.0
    /// Kekuatan kembang/kempis per cap pada kekuatan 1.
    static let radialAmountPerDab = 0.06
    /// Jumlah cap bila coretan hanya ketukan atau jalur sangat pendek (kembang/kempis).
    static let holdDabs = 10

    // MARK: Medan

    /// Titik di sepanjang jalur dengan jarak `spacing` (dan titik akhir). Panjang jalur dikembalikan juga.
    static func resample(_ points: [WarpPoint], spacing: Double) -> (points: [WarpPoint], length: Double) {
        guard let first = points.first else { return ([], 0.0) }
        var result: [WarpPoint] = [first]
        var total = 0.0
        var carried = 0.0
        if points.count < 2 || spacing <= 0.0 { return (result, 0.0) }
        for i in 1..<points.count {
            let a = points[i - 1]
            let b = points[i]
            let dx = b.x - a.x
            let dy = b.y - a.y
            let seg = (dx * dx + dy * dy).squareRoot()
            if seg < 1e-12 { continue }
            total += seg
            var d = spacing - carried
            while d <= seg {
                let t = d / seg
                result.append(WarpPoint(x: a.x + dx * t, y: a.y + dy * t))
                d += spacing
            }
            carried = seg - (d - spacing)
        }
        if let last = points.last, let tail = result.last {
            let ex = last.x - tail.x
            let ey = last.y - tail.y
            if (ex * ex + ey * ey).squareRoot() > 1e-9 {
                result.append(last)
            }
        }
        return (result, total)
    }

    /// Panjang jalur (satuan lebar gambar).
    static func pathLength(_ points: [WarpPoint]) -> Double {
        var total = 0.0
        if points.count < 2 { return 0.0 }
        for i in 1..<points.count {
            let dx = points[i].x - points[i - 1].x
            let dy = points[i].y - points[i - 1].y
            total += (dx * dx + dy * dy).squareRoot()
        }
        return total
    }

    /// Membuat medan dari semua coretan langkah. `width` x `height` = ukuran gambar (piksel).
    static func buildField(width: Int, height: Int, spec: RetouchSpec) -> WarpField {
        var field = WarpField(width: width, height: height)
        let aspect = field.aspect
        let strength = fkClamp(spec.strength, 0.0, 1.0)
        if strength <= 0.0 { return field }

        for stroke in spec.strokes {
            var points: [WarpPoint] = []
            for p in stroke.points {
                if p.x.isFinite && p.y.isFinite {
                    points.append(WarpPoint(x: p.x, y: p.y * aspect))
                }
            }
            if points.isEmpty { continue }
            let radius = max(0.0005, stroke.size / 2.0)
            let length = pathLength(points)

            var spacing = radius / dabsPerRadius
            if length / spacing > Double(maxDabsPerStroke) {
                spacing = length / Double(maxDabsPerStroke)
            }

            switch spec.warpMode {
            case WarpMode.push:
                if length < 1e-9 { continue }
                let path = resample(points, spacing: spacing).points
                if path.count < 2 { continue }
                for k in 1..<path.count {
                    let a = path[k - 1]
                    let b = path[k]
                    field.dab(mode: WarpMode.push,
                              cx: (a.x + b.x) / 2.0, cy: (a.y + b.y) / 2.0, radius: radius,
                              moveX: (b.x - a.x) * strength, moveY: (b.y - a.y) * strength, amount: 0.0)
                }
            case WarpMode.grow, WarpMode.shrink:
                var centers: [WarpPoint] = []
                if length < radius / 8.0 {
                    centers = [WarpPoint](repeating: points[0], count: holdDabs)
                } else {
                    centers = resample(points, spacing: spacing).points
                }
                let amount = radialAmountPerDab * strength
                for c in centers {
                    field.dab(mode: spec.warpMode, cx: c.x, cy: c.y, radius: radius,
                              moveX: 0.0, moveY: 0.0, amount: amount)
                }
            }
        }
        return field
    }

    // MARK: Kotak yang terkena

    /// Kotak piksel yang nilainya bisa berubah, dan pergeseran terbesar (piksel). nil bila medan kosong.
    static func activeArea(of field: WarpField, width: Int, height: Int) -> (region: PixelPatch.Region, maxShift: Double)? {
        var imin = Int.max
        var imax = -1
        var jmin = Int.max
        var jmax = -1
        var maxMagnitude = 0.0
        for j in 0..<field.gh {
            for i in 0..<field.gw {
                let k = j * field.gw + i
                let ax = abs(field.fx[k])
                let ay = abs(field.fy[k])
                if ax + ay > 1e-9 {
                    if i < imin { imin = i }
                    if i > imax { imax = i }
                    if j < jmin { jmin = j }
                    if j > jmax { jmax = j }
                    let m = (ax * ax + ay * ay).squareRoot()
                    if m > maxMagnitude { maxMagnitude = m }
                }
            }
        }
        if imax < 0 || jmax < 0 { return nil }

        let cellW = Double(width) / Double(field.gw)
        let cellH = Double(height) / Double(field.gh)
        let x0 = Int(((Double(imin) - 0.5) * cellW - 0.5).rounded(FloatingPointRoundingRule.down)) - 1
        let x1 = Int(((Double(imax) + 1.5) * cellW - 0.5).rounded(FloatingPointRoundingRule.up)) + 1
        let y0 = Int(((Double(jmin) - 0.5) * cellH - 0.5).rounded(FloatingPointRoundingRule.down)) - 1
        let y1 = Int(((Double(jmax) + 1.5) * cellH - 0.5).rounded(FloatingPointRoundingRule.up)) + 1
        let wanted = PixelPatch.Region(x: x0, y: y0, width: x1 - x0 + 1, height: y1 - y0 + 1)
        guard let region = PixelPatch.clamp(wanted, width: width, height: height) else { return nil }
        return (region, maxMagnitude * Double(width))
    }

    // MARK: Pemetaan ulang piksel

    /// Menghitung piksel `outRegion` dengan memetakan ulang `source` (piksel `sourceRegion`).
    /// `outRegion` harus berada di dalam `sourceRegion`; keduanya dalam koordinat gambar (y ke bawah).
    static func remap(source: [UInt8], sourceRegion: PixelPatch.Region, outRegion: PixelPatch.Region,
                      imageWidth: Int, imageHeight: Int, field: WarpField) -> [UInt8] {
        let sw = sourceRegion.width
        let sh = sourceRegion.height
        let ow = outRegion.width
        let oh = outRegion.height
        var out = [UInt8](repeating: 0, count: ow * oh * 4)
        if sw < 1 || sh < 1 || ow < 1 || oh < 1 || source.count < sw * sh * 4 { return out }

        let imgW = Double(imageWidth)
        let imgH = Double(imageHeight)
        let gwD = Double(field.gw)
        let ghD = Double(field.gh)
        let gw = field.gw
        let fx = field.fx
        let fy = field.fy

        // Indeks dan bobot kolom grid dihitung sekali untuk semua baris.
        var colI0 = [Int](repeating: 0, count: ow)
        var colI1 = [Int](repeating: 0, count: ow)
        var colT = [Double](repeating: 0.0, count: ow)
        for c in 0..<ow {
            let x = outRegion.x + c
            let g = min(max((Double(x) + 0.5) / imgW * gwD - 0.5, 0.0), gwD - 1.0)
            let i0 = Int(g)
            colI0[c] = i0
            colI1[c] = min(i0 + 1, field.gw - 1)
            colT[c] = g - Double(i0)
        }

        for r in 0..<oh {
            let y = outRegion.y + r
            let gRow = min(max((Double(y) + 0.5) / imgH * ghD - 0.5, 0.0), ghD - 1.0)
            let j0 = Int(gRow)
            let j1 = min(j0 + 1, field.gh - 1)
            let ty = gRow - Double(j0)
            let row0 = j0 * gw
            let row1 = j1 * gw

            for c in 0..<ow {
                let x = outRegion.x + c
                let i0 = colI0[c]
                let i1 = colI1[c]
                let tx = colT[c]

                let topX = fx[row0 + i0] * (1.0 - tx) + fx[row0 + i1] * tx
                let botX = fx[row1 + i0] * (1.0 - tx) + fx[row1 + i1] * tx
                let topY = fy[row0 + i0] * (1.0 - tx) + fy[row0 + i1] * tx
                let botY = fy[row1 + i0] * (1.0 - tx) + fy[row1 + i1] * tx
                let shiftX = (topX * (1.0 - ty) + botX * ty) * imgW
                let shiftY = (topY * (1.0 - ty) + botY * ty) * imgW

                let o = (r * ow + c) * 4
                if abs(shiftX) < 0.002 && abs(shiftY) < 0.002 {
                    let s = ((y - sourceRegion.y) * sw + (x - sourceRegion.x)) * 4
                    out[o] = source[s]
                    out[o + 1] = source[s + 1]
                    out[o + 2] = source[s + 2]
                    out[o + 3] = source[s + 3]
                    continue
                }

                // Koordinat sumber: jepit ke gambar dulu, lalu ke kotak sumber.
                let sxImage = min(max(Double(x) - shiftX, 0.0), imgW - 1.0)
                let syImage = min(max(Double(y) - shiftY, 0.0), imgH - 1.0)
                let sx = min(max(sxImage - Double(sourceRegion.x), 0.0), Double(sw - 1))
                let sy = min(max(syImage - Double(sourceRegion.y), 0.0), Double(sh - 1))
                let ix = Int(sx)
                let iy = Int(sy)
                let ix1 = min(ix + 1, sw - 1)
                let iy1 = min(iy + 1, sh - 1)
                let wx = sx - Double(ix)
                let wy = sy - Double(iy)
                let w00 = (1.0 - wx) * (1.0 - wy)
                let w10 = wx * (1.0 - wy)
                let w01 = (1.0 - wx) * wy
                let w11 = wx * wy
                let p00 = (iy * sw + ix) * 4
                let p10 = (iy * sw + ix1) * 4
                let p01 = (iy1 * sw + ix) * 4
                let p11 = (iy1 * sw + ix1) * 4
                for ch in 0..<4 {
                    let s00 = Double(source[p00 + ch]) * w00
                    let s10 = Double(source[p10 + ch]) * w10
                    let s01 = Double(source[p01 + ch]) * w01
                    let s11 = Double(source[p11 + ch]) * w11
                    let v = s00 + s10 + s01 + s11
                    out[o + ch] = UInt8(min(max(v + 0.5, 0.0), 255.0))
                }
            }
        }
        return out
    }

    // MARK: Langkah

    /// Menerapkan langkah warp pada citra (extent mulai di (0, 0)).
    static func apply(_ spec: RetouchSpec, to image: CIImage, context: CIContext) -> CIImage {
        guard let size = PixelPatch.pixelSize(of: image), size.width >= 2, size.height >= 2 else { return image }
        if spec.strokes.isEmpty { return image }

        let field = buildField(width: size.width, height: size.height, spec: spec)
        guard let area = activeArea(of: field, width: size.width, height: size.height) else { return image }

        let margin = Int(area.maxShift.rounded(FloatingPointRoundingRule.up)) + 2
        let wantedSource = PixelPatch.Region(x: area.region.x - margin, y: area.region.y - margin,
                                             width: area.region.width + 2 * margin,
                                             height: area.region.height + 2 * margin)
        guard let sourceRegion = PixelPatch.clamp(wantedSource, width: size.width, height: size.height),
              let bytes = PixelPatch.read(image, region: sourceRegion, context: context) else {
            return image
        }
        let warped = remap(source: bytes, sourceRegion: sourceRegion, outRegion: area.region,
                           imageWidth: size.width, imageHeight: size.height, field: field)
        guard let patch = PixelPatch.image(fromRGBA: warped, width: area.region.width,
                                           height: area.region.height) else {
            return image
        }
        return PixelPatch.replacing(area.region, in: image, with: patch)
    }
}
