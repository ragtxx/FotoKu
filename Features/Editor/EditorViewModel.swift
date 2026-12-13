import Foundation
import SwiftUI
import UIKit
import CoreImage

/// Penghitung aman-thread untuk membuang hasil render yang sudah usang ("yang terbaru menang").
final class TokenCounter {
    private var value = 0
    private let lock = NSLock()

    func next() -> Int {
        lock.lock()
        value += 1
        let v = value
        lock.unlock()
        return v
    }

    func current() -> Int {
        lock.lock()
        let v = value
        lock.unlock()
        return v
    }
}

/// Mengelola satu proyek yang sedang disunting: riwayat, render pratinjau, simpan otomatis, ekspor.
final class EditorViewModel: ObservableObject {
    let projectID: UUID
    let store: ProjectStore

    @Published var displayImage: UIImage? = nil
    @Published var isLoading = true
    @Published var loadFailed = false
    @Published var projectName: String = ""
    @Published var canUndo = false
    @Published var canRedo = false
    @Published var historyEntries: [HistoryEntry] = []
    @Published var historyIndex = 0
    @Published var isExporting = false

    private(set) var doc: ProjectDocument?
    private var history = HistoryStack(initial: EditState(), label: "Foto asli")
    private var base: CIImage?
    private var pending: EditStep?
    private let renderQueue = DispatchQueue(label: "app.fotoku.render", qos: .userInitiated)
    private let tokens = TokenCounter()
    private var saveWork: DispatchWorkItem?

    init(projectID: UUID, store: ProjectStore = ProjectStore.shared) {
        self.projectID = projectID
        self.store = store
    }

    var state: EditState {
        return history.current
    }

    // MARK: Memuat

    func load() {
        if doc != nil { return }
        let id = projectID
        let store = self.store
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var loaded: ProjectDocument? = nil
            var baseImage: CIImage? = nil
            if let d = try? store.load(id: id),
               let cg = ImageLoader.thumbnail(url: store.originalURL(for: d), maxPixel: 2048) {
                loaded = d
                baseImage = CIImage(cgImage: cg)
            }
            DispatchQueue.main.async {
                guard let self = self else { return }
                guard let d = loaded, let b = baseImage else {
                    self.loadFailed = true
                    self.isLoading = false
                    return
                }
                self.doc = d
                self.base = b
                self.projectName = d.name
                self.history = HistoryStack(initial: d.state, label: L("Foto asli"))
                self.isLoading = false
                self.syncHistoryInfo()
                self.requestRender()
            }
        }
    }

    // MARK: Riwayat

    private func syncHistoryInfo() {
        canUndo = history.canUndo
        canRedo = history.canRedo
        historyEntries = history.entries
        historyIndex = history.index
    }

    func commit(_ step: EditStep, label: String) {
        var s = history.current
        s.steps.append(step)
        history.push(s, label: label)
        pending = nil
        didChangeState()
    }

    func commitState(_ newState: EditState, label: String) {
        history.push(newState, label: label)
        pending = nil
        didChangeState()
    }

    func undo() {
        if history.undo() != nil { pending = nil; didChangeState() }
    }

    func redo() {
        if history.redo() != nil { pending = nil; didChangeState() }
    }

    func jump(to index: Int) {
        if history.jump(to: index) != nil { pending = nil; didChangeState() }
    }

    /// Kembali ke foto asli. Masih bisa di-undo.
    func resetAll() {
        if history.current.isEmpty { return }
        commitState(EditState(), label: L("Reset"))
    }

    private func didChangeState() {
        syncHistoryInfo()
        requestRender()
        scheduleSave()
    }

    // MARK: Pratinjau sementara (slider)

    func setPending(_ step: EditStep?) {
        pending = step
        requestRender()
    }

    // MARK: Aksi cepat

    func rotate90(clockwise: Bool) {
        commit(EditStep.rotating90(clockwise ? 1 : 3), label: L("Putar 90°"))
    }

    func flip(horizontal: Bool) {
        commit(EditStep.flipping(horizontal: horizontal, vertical: !horizontal),
               label: horizontal ? L("Cermin horizontal") : L("Cermin vertikal"))
    }

    // MARK: Render

    func requestRender() {
        guard let base = self.base else { return }
        let token = tokens.next()
        let counter = tokens
        let currentState = history.current
        let pend = pending
        let assets = store.assetResolver(for: projectID)
        renderQueue.async { [weak self] in
            if counter.current() != token { return }
            let out = RenderEngine.shared.render(base: base, state: currentState, pending: pend, assets: assets)
            guard let cg = RenderEngine.shared.makeCGImage(out) else { return }
            let image = UIImage(cgImage: cg)
            DispatchQueue.main.async {
                guard let self = self else { return }
                if counter.current() != token { return }
                self.displayImage = image
            }
        }
    }

    // MARK: Simpan otomatis

    func scheduleSave() {
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.saveNow()
        }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }

    func saveNow() {
        saveWork?.cancel()
        saveWork = nil
        guard var d = doc else { return }
        d.state = history.current
        d.name = projectName
        doc = d
        let store = self.store
        let thumbSource = displayImage?.cgImage
        DispatchQueue.global(qos: .utility).async {
            try? store.save(d)
            if let cg = thumbSource {
                store.writeThumbnail(cgImage: cg, id: d.id)
            }
        }
    }

    func rename(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return }
        projectName = trimmed
        scheduleSave()
    }

    // MARK: Ekspor

    func export(format: ExportFormat, watermark: Bool, completion: @escaping (Result<URL, Error>) -> Void) {
        guard var d = doc else { return }
        d.state = history.current
        d.name = projectName
        let snapshot = d
        let store = self.store
        let text: String? = watermark ? L("Dibuat dengan FotoKu") : nil
        isExporting = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var result: Result<URL, Error>
            do {
                let data = try Exporter.exportData(doc: snapshot, store: store, format: format, watermark: text)
                let url = try Exporter.writeTemporaryFile(data, baseName: snapshot.name, ext: format.fileExtension)
                result = .success(url)
            } catch {
                result = .failure(error)
            }
            DispatchQueue.main.async {
                self?.isExporting = false
                completion(result)
            }
        }
    }
}
