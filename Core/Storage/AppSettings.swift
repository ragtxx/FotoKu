import Foundation
import SwiftUI

/// Format berkas ekspor.
enum ExportFormat: String, CaseIterable, Identifiable {
    case jpegHigh
    case jpegMedium
    case jpegLow
    case png

    var id: String { return rawValue }

    var isPNG: Bool { return self == .png }

    var quality: Double {
        switch self {
        case .jpegHigh: return 0.95
        case .jpegMedium: return 0.8
        case .jpegLow: return 0.55
        case .png: return 1.0
        }
    }

    var fileExtension: String { return isPNG ? "png" : "jpg" }

    var title: String {
        switch self {
        case .jpegHigh: return L("JPEG kualitas tinggi")
        case .jpegMedium: return L("JPEG kualitas sedang")
        case .jpegLow: return L("JPEG kualitas rendah")
        case .png: return L("PNG (tanpa kehilangan)")
        }
    }
}

/// Pengaturan aplikasi yang disimpan di UserDefaults.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    @Published var importSize: ImportSizeOption {
        didSet { defaults.set(importSize.rawValue, forKey: "importSize") }
    }

    @Published var exportFormat: ExportFormat {
        didSet { defaults.set(exportFormat.rawValue, forKey: "exportFormat") }
    }

    @Published var watermarkOn: Bool {
        didSet { defaults.set(watermarkOn, forKey: "watermarkOn") }
    }

    @Published var signatureText: String {
        didSet { defaults.set(signatureText, forKey: "signatureText") }
    }

    @Published var hideStatusBar: Bool {
        didSet { defaults.set(hideStatusBar, forKey: "hideStatusBar") }
    }

    init() {
        let d = UserDefaults.standard
        importSize = ImportSizeOption(rawValue: d.string(forKey: "importSize") ?? "") ?? .ask
        exportFormat = ExportFormat(rawValue: d.string(forKey: "exportFormat") ?? "") ?? .jpegHigh
        watermarkOn = d.bool(forKey: "watermarkOn")
        signatureText = d.string(forKey: "signatureText") ?? ""
        hideStatusBar = d.bool(forKey: "hideStatusBar")
    }
}
