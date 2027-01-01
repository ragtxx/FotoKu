import CoreImage
import CoreGraphics

/// Kurva nada, penyesuaian RGB, dan warna sorotan/midtone.
/// Semua memakai filter bawaan Core Image; tidak ada kernel buatan sendiri.
enum ColorPipeline {

    // MARK: Kurva nada

    /// Merapikan titik kontrol: di dalam 0...1, terurut menurut x, tanpa x kembar,
    /// dan selalu ada titik di x = 0 dan x = 1 (ujung diperpanjang datar bila belum ada).
    static func normalizedPoints(_ points: [CurvePoint]) -> [CurvePoint] {
        var list: [CurvePoint] = []
        for p in points {
            list.append(CurvePoint(x: fkClamp(p.x, 0, 1), y: fkClamp(p.y, 0, 1)))
        }
        list.sort { $0.x < $1.x }
        var out: [CurvePoint] = []
        for p in list {
            if let last = out.last, p.x - last.x < 0.0005 { continue }
            out.append(p)
        }
        if out.isEmpty {
            return [CurvePoint(x: 0, y: 0), CurvePoint(x: 1, y: 1)]
        }
        if out[0].x > 0.0005 {
            out.insert(CurvePoint(x: 0, y: out[0].y), at: 0)
        }
        if let last = out.last, last.x < 0.9995 {
            out.append(CurvePoint(x: 1, y: last.y))
        }
        return out
    }

    /// Tabel nilai kurva: `count` entri untuk x = 0...1 dengan jarak sama. Interpolasi kubik yang
    /// menjaga kemonotonan (Fritsch-Carlson), jadi kurva tidak melampaui titik kontrolnya.
    static func curveTable(_ points: [CurvePoint], count: Int = 256) -> [Double] {
        let pts = normalizedPoints(points)
        let n = pts.count
        var xs: [Double] = []
        var ys: [Double] = []
        for p in pts {
            xs.append(p.x)
            ys.append(p.y)
        }
        var delta = [Double](repeating: 0, count: n - 1)
        for i in 0..<(n - 1) {
            delta[i] = (ys[i + 1] - ys[i]) / (xs[i + 1] - xs[i])
        }
        var m = [Double](repeating: 0, count: n)
        m[0] = delta[0]
        m[n - 1] = delta[n - 2]
        if n > 2 {
            for i in 1..<(n - 1) {
                if delta[i - 1] * delta[i] <= 0 {
                    m[i] = 0
                } else {
                    m[i] = (delta[i - 1] + delta[i]) / 2
                }
            }
        }
        for i in 0..<(n - 1) {
            if abs(delta[i]) < 1e-12 {
                m[i] = 0
                m[i + 1] = 0
            } else {
                let a = m[i] / delta[i]
                let b = m[i + 1] / delta[i]
                let s = a * a + b * b
                if s > 9 {
                    let t = 3.0 / s.squareRoot()
                    m[i] = t * a * delta[i]
                    m[i + 1] = t * b * delta[i]
                }
            }
        }

        let size = max(count, 2)
        var table = [Double](repeating: 0, count: size)
        var seg = 0
        for k in 0..<size {
            let x = Double(k) / Double(size - 1)
            while seg < n - 2 && x > xs[seg + 1] {
                seg += 1
            }
            let h = xs[seg + 1] - xs[seg]
            let t = fkClamp((x - xs[seg]) / h, 0, 1)
            let t2 = t * t
            let t3 = t2 * t
            let h00 = 2 * t3 - 3 * t2 + 1
            let h10 = t3 - 2 * t2 + t
            let h01 = -2 * t3 + 3 * t2
            let h11 = t3 - t2
            let y = h00 * ys[seg] + h10 * h * m[seg] + h01 * ys[seg + 1] + h11 * h * m[seg + 1]
            table[k] = fkClamp(y, 0, 1)
        }
        return table
    }

    /// Nilai tabel pada x (0...1), diinterpolasi lurus di antara dua entri terdekat.
    static func sample(_ table: [Double], at x: Double) -> Double {
        if table.isEmpty { return x }
        let pos = fkClamp(x, 0, 1) * Double(table.count - 1)
        let i = Int(pos.rounded(.down))
        if i >= table.count - 1 { return table[table.count - 1] }
        let f = pos - Double(i)
        return table[i] * (1 - f) + table[i + 1] * f
    }

    /// Tabel akhir tiga saluran: kurva utama lebih dulu, lalu kurva tiap saluran.
    /// Isinya `count` kelompok (merah, hijau, biru) berurutan, nilai 0...1.
    static func combinedTable(_ p: CurvesParams, count: Int = 256) -> [Float] {
        let master = curveTable(p.master, count: count)
        let red = curveTable(p.red, count: count)
        let green = curveTable(p.green, count: count)
        let blue = curveTable(p.blue, count: count)
        var out = [Float](repeating: 0, count: count * 3)
        for i in 0..<count {
            let m = master[i]
            out[i * 3] = Float(sample(red, at: m))
            out[i * 3 + 1] = Float(sample(green, at: m))
            out[i * 3 + 2] = Float(sample(blue, at: m))
        }
        return out
    }

    /// Menerapkan kurva nada lewat `CIColorCurves` (tabel warna 256 entri, ruang sRGB).
    static func curves(_ p: CurvesParams, _ img: CIImage) -> CIImage {
        if p.isIdentity { return img }
        let count = 256
        let floats = combinedTable(p, count: count)
        let data = floats.withUnsafeBufferPointer { buffer in
            return Data(buffer: buffer)
        }
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        return img.fk("CIColorCurves", [
            "inputCurvesData": data,
            "inputCurvesDomain": CIVector(x: 0, y: 1),
            "inputColorSpace": space
        ])
    }

    // MARK: Penyesuaian RGB

    /// Penguat tiap saluran: 1 + 0,6 x nilai (jadi 0,4 kali sampai 1,6 kali).
    static func rgbAdjust(_ p: RGBAdjustParams, _ img: CIImage) -> CIImage {
        if p.isIdentity { return img }
        let r = CGFloat(1.0 + 0.6 * fkClamp(p.red, -1, 1))
        let g = CGFloat(1.0 + 0.6 * fkClamp(p.green, -1, 1))
        let b = CGFloat(1.0 + 0.6 * fkClamp(p.blue, -1, 1))
        return img.fk("CIColorMatrix", [
            "inputRVector": CIVector(x: r, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: g, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: b, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0)
        ])
    }

    // MARK: Warna sorotan dan midtone

    /// Kecerahan tiap piksel (0...1, skala sRGB supaya sesuai penglihatan) sebagai citra abu-abu buram penuh.
    static func luminanceMap(of img: CIImage) -> CIImage {
        let weights = CIVector(x: 0.2126, y: 0.7152, z: 0.0722, w: 0)
        let map = img.fk("CILinearToSRGBToneCurve").fk("CIColorMatrix", [
            "inputRVector": weights,
            "inputGVector": weights,
            "inputBVector": weights,
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 1)
        ])
        // Penambahan alfa membuat hasilnya tak berbatas; dibatasi ke ukuran foto.
        let e = img.extent
        if e.isInfinite || e.isEmpty { return map }
        return map.cropped(to: e)
    }

    /// Hasil = clamp(scale x kecerahan + bias, 0, 1) pada citra abu-abu buram penuh.
    private static func linearMap(_ luma: CIImage, scale: CGFloat, bias: CGFloat) -> CIImage {
        return luma.fk("CIColorMatrix", [
            "inputRVector": CIVector(x: scale, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: scale, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: scale, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputBiasVector": CIVector(x: bias, y: bias, z: bias, w: 0)
        ]).fk("CIColorClamp", [
            "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1)
        ])
    }

    /// Bobot sorotan: 0 sampai kecerahan 0,5, lalu naik lurus sampai 1 di putih.
    static func highlightWeight(_ luma: CIImage) -> CIImage {
        return linearMap(luma, scale: 2, bias: -1)
    }

    /// Bobot midtone: segitiga yang puncaknya 1 di kecerahan 0,5 dan 0 di hitam maupun putih.
    static func midtoneWeight(_ luma: CIImage) -> CIImage {
        let up = linearMap(luma, scale: 2, bias: 0)
        let down = linearMap(luma, scale: -2, bias: 2)
        return up.fk("CIDarkenBlendMode", ["inputBackgroundImage": down])
    }

    private static func scaled(_ weight: CIImage, by amount: Double) -> CIImage {
        let a = CGFloat(fkClamp(amount, 0, 1))
        return weight.fk("CIColorMatrix", [
            "inputRVector": CIVector(x: a, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: a, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: a, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0)
        ])
    }

    /// Foto diberi warna (hue dan saturasi dari `color`, terang-gelap tetap milik foto),
    /// dan bentuk transparan foto dipertahankan.
    private static func tinted(_ img: CIImage, color: RGBAColor) -> CIImage {
        let layer = CIImage.fkSolid(color.withAlpha(1.0), rect: img.extent)
        let blended = layer.fk("CIColorBlendMode", ["inputBackgroundImage": img])
        return blended.fk("CISourceInCompositing", ["inputBackgroundImage": img]).cropped(to: img.extent)
    }

    /// Memberi warna pada area terang dan area sedang. Bobot dihitung dari kecerahan foto semula.
    static func toneColor(_ p: ToneColorParams, _ img: CIImage) -> CIImage {
        if p.isIdentity { return img }
        let e = img.extent
        if e.isInfinite || e.isEmpty { return img }
        let luma = luminanceMap(of: img)
        var out = img
        if p.highlightAmount > 0.0005 {
            let mask = scaled(highlightWeight(luma), by: p.highlightAmount)
            out = tinted(out, color: p.highlightColor).fkMasked(background: out, mask: mask)
        }
        if p.midtoneAmount > 0.0005 {
            let mask = scaled(midtoneWeight(luma), by: p.midtoneAmount)
            out = tinted(out, color: p.midtoneColor).fkMasked(background: out, mask: mask)
        }
        return out.cropped(to: e)
    }
}
