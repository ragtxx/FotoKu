import Foundation
import SwiftUI
import CoreTransferable
import UniformTypeIdentifiers

/// Foto yang dipilih dari album, disalin ke berkas sementara (tanpa memuat seluruh isinya ke memori).
struct PickedImageFile: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { (received: ReceivedTransferredFile) -> PickedImageFile in
            let dir = FileManager.default.temporaryDirectory
                .appendingPathComponent("picked-" + UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let dest = dir.appendingPathComponent(received.file.lastPathComponent)
            try FileManager.default.copyItem(at: received.file, to: dest)
            return PickedImageFile(url: dest)
        }
    }
}

/// Mengelola daftar proyek di beranda.
final class HomeViewModel: ObservableObject {
    @Published var projects: [ProjectSummary] = []
    @Published var isBusy = false
    @Published var errorMessage: String? = nil
    @Published var askSizeFor: URL? = nil
    @Published var openProjectID: UUID? = nil

    private let store: ProjectStore

    init(store: ProjectStore = ProjectStore.shared) {
        self.store = store
    }

    func reload() {
        let store = self.store
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let items = store.list()
            DispatchQueue.main.async {
                self?.projects = items
            }
        }
    }

    /// Hanya untuk tangkapan layar otomatis di CI (argumen -FKDemo). Tidak aktif saat pemakaian biasa.
    func prepareDemoIfNeeded() {
        if !DemoMode.isEnabled { return }
        let store = self.store
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var openID: UUID? = store.list().first?.id
            if openID == nil, let url = DemoMode.writeSampleFile() {
                if var doc = try? store.createFromFile(url, name: "Contoh Pemandangan", option: .maximum) {
                    var adjust = AdjustParams()
                    adjust.saturation = 0.25
                    adjust.vignette = 0.35
                    doc.state.steps.append(EditStep.adjusting(adjust))
                    try? store.save(doc)
                    openID = doc.id
                }
                try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
            }
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.reload()
                if DemoMode.opensEditor, !DemoMode.didAutoOpen, let id = openID {
                    DemoMode.didAutoOpen = true
                    self.openProjectID = id
                }
            }
        }
    }

    static func defaultName() -> String {
        let f = DateFormatter()
        f.dateFormat = "d MMM yyyy HH.mm"
        return L("Proyek") + " " + f.string(from: Date())
    }

    // MARK: Impor

    /// Dipanggil setelah foto dipilih dari album atau kamera.
    func handlePicked(url: URL, setting: ImportSizeOption) {
        switch setting {
        case .maximum:
            createProject(from: url, option: .maximum)
        case .fast:
            createProject(from: url, option: .fast)
        case .ask:
            let size = ImageLoader.pixelSize(url: url)
            let longSide = max(size?.width ?? 0, size?.height ?? 0)
            if longSide > 2600 {
                askSizeFor = url
            } else {
                createProject(from: url, option: .maximum)
            }
        }
    }

    func createProject(from url: URL, option: ImportSizeOption) {
        isBusy = true
        askSizeFor = nil
        let store = self.store
        let name = HomeViewModel.defaultName()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var created: ProjectDocument? = nil
            var failed = false
            do {
                created = try store.createFromFile(url, name: name, option: option)
            } catch {
                failed = true
            }
            try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.isBusy = false
                if let doc = created {
                    self.reload()
                    self.openProjectID = doc.id
                } else if failed {
                    self.errorMessage = L("Foto tidak bisa dibuka. Coba foto lain.")
                }
            }
        }
    }

    func createBlank(width: Int, height: Int, color: RGBAColor) {
        isBusy = true
        let store = self.store
        let name = HomeViewModel.defaultName()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let doc = try? store.createBlank(width: width, height: height, color: color, name: name)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.isBusy = false
                if let d = doc {
                    self.reload()
                    self.openProjectID = d.id
                } else {
                    self.errorMessage = L("Kanvas kosong tidak bisa dibuat.")
                }
            }
        }
    }

    // MARK: Kelola

    func rename(_ id: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return }
        store.rename(id: id, to: trimmed)
        reload()
    }

    func duplicate(_ summary: ProjectSummary) {
        let store = self.store
        let newName = summary.name + " " + L("(salinan)")
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            _ = try? store.duplicate(id: summary.id, newName: newName)
            DispatchQueue.main.async {
                self?.reload()
            }
        }
    }

    func delete(_ id: UUID) {
        store.delete(id: id)
        reload()
    }
}
