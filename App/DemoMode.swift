import Foundation
import UIKit

/// Mode contoh untuk tangkapan layar otomatis di CI. Hanya aktif bila aplikasi dijalankan
/// dengan argumen "-FKDemo" (tidak pernah aktif saat dipakai biasa).
enum DemoMode {
    static var isEnabled: Bool {
        return ProcessInfo.processInfo.arguments.contains("-FKDemo")
    }

    /// Agar editor hanya dibuka otomatis sekali per peluncuran.
    static var didAutoOpen = false

    static var opensEditor: Bool {
        return ProcessInfo.processInfo.arguments.contains("-FKDemoOpen")
    }

    /// Gambar contoh (langit senja, matahari, pegunungan) yang dibuat sepenuhnya lewat kode.
    static func makeSampleImage(width: Int, height: Int) -> UIImage {
        let w = CGFloat(width)
        let h = CGFloat(height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            let space = CGColorSpaceCreateDeviceRGB()
            let colors = [
                UIColor(red: 0.98, green: 0.55, blue: 0.45, alpha: 1).cgColor,
                UIColor(red: 0.99, green: 0.85, blue: 0.50, alpha: 1).cgColor,
                UIColor(red: 0.45, green: 0.70, blue: 0.95, alpha: 1).cgColor
            ] as CFArray
            let locations: [CGFloat] = [0.0, 0.45, 1.0]
            if let gradient = CGGradient(colorsSpace: space, colors: colors, locations: locations) {
                cg.drawLinearGradient(gradient,
                                      start: CGPoint(x: 0, y: h),
                                      end: CGPoint(x: 0, y: 0),
                                      options: [])
            }

            UIColor(white: 1.0, alpha: 0.92).setFill()
            UIBezierPath(ovalIn: CGRect(x: w * 0.64, y: h * 0.14, width: w * 0.15, height: w * 0.15)).fill()

            UIColor(red: 0.38, green: 0.30, blue: 0.58, alpha: 1).setFill()
            let far = UIBezierPath()
            far.move(to: CGPoint(x: 0, y: h))
            far.addLine(to: CGPoint(x: 0, y: h * 0.66))
            far.addLine(to: CGPoint(x: w * 0.22, y: h * 0.46))
            far.addLine(to: CGPoint(x: w * 0.42, y: h * 0.66))
            far.addLine(to: CGPoint(x: w * 0.68, y: h * 0.42))
            far.addLine(to: CGPoint(x: w, y: h * 0.70))
            far.addLine(to: CGPoint(x: w, y: h))
            far.close()
            far.fill()

            UIColor(red: 0.18, green: 0.14, blue: 0.34, alpha: 1).setFill()
            let near = UIBezierPath()
            near.move(to: CGPoint(x: 0, y: h))
            near.addLine(to: CGPoint(x: 0, y: h * 0.84))
            near.addLine(to: CGPoint(x: w * 0.30, y: h * 0.64))
            near.addLine(to: CGPoint(x: w * 0.56, y: h * 0.86))
            near.addLine(to: CGPoint(x: w * 0.80, y: h * 0.62))
            near.addLine(to: CGPoint(x: w, y: h * 0.82))
            near.addLine(to: CGPoint(x: w, y: h))
            near.close()
            near.fill()
        }
    }

    /// Menulis gambar contoh ke berkas JPEG sementara.
    static func writeSampleFile() -> URL? {
        let image = makeSampleImage(width: 1600, height: 1200)
        guard let data = image.jpegData(compressionQuality: 0.92) else { return nil }
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("demo-" + UUID().uuidString, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let url = dir.appendingPathComponent("Contoh.jpg")
            try data.write(to: url, options: [.atomic])
            return url
        } catch {
            return nil
        }
    }
}
