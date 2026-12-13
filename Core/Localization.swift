import Foundation

/// Mengambil teks terjemahan dari String Catalog (Localizable.xcstrings).
/// Kunci adalah teks bahasa Indonesia; terjemahan Inggris ada di katalog.
func L(_ key: String) -> String {
    return NSLocalizedString(key, comment: "")
}

/// Versi dengan format, contoh: LF("%d foto", 3).
func LF(_ key: String, _ args: CVarArg...) -> String {
    return String(format: NSLocalizedString(key, comment: ""), arguments: args)
}
