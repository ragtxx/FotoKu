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
    /// Objek mengambang yang ditampilkan di atas kanvas (teks, balon, stiker).
    @Published var displayObjects: [CanvasObject] = []
    /// Lapisan merah transparan yang menandai area terpilih (hanya saat panel Seleksi terbuka).
    @Published var selectionOverlay: UIImage? = nil

    private(set) var doc: ProjectDocument?
    private var history = HistoryStack(initial: EditState(), label: "Foto asli")
    private var base: CIImage?
    private var pending: EditStep?
    private var pendingObjects: [CanvasObject]?
    private var objectCommitWork: DispatchWorkItem?
    private var overlayVisible = false
    private let overlayTokens = TokenCounter()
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
            let loadedDoc = loaded
            let loadedBase = baseImage
            DispatchQueue.main.async {
                guard let self = self else { return }
                guard let d = loadedDoc, let b = loadedBase else {
                    self.loadFailed = true
                    self.isLoading = false
                    return
                }
                self.doc = d
                self.base = b
                self.projectName = d.name
                self.history = HistoryStack(initial: d.state, label: L("Foto asli"))
                self.isLoading = false
                self.syncObjects()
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
        flushPendingObjects()
        let s = EditorViewModel.applying(step, to: history.current)
        history.push(s, label: label)
        pending = nil
        didChangeState()
    }

    /// Menambah langkah ke keadaan. Langkah geometri mengubah bingkai, jadi objek dan coretan yang
    /// masih mengambang ditempelkan ke gambar lebih dulu (dalam satu tahap riwayat yang sama) dan
    /// seleksi dikosongkan (mask lama tidak cocok lagi dengan bingkai baru). Langkah warna, efek,
    /// dan distorsi membawa salinan seleksi yang aktif.
    static func applying(_ step: EditStep, to state: EditState) -> EditState {
        var s = state
        var applied = step
        if step.isGeometric {
            s = EditorViewModel.bakingLive(in: s)
            s.selection = nil
        } else {
            applied = EditorViewModel.attachingSelection(to: step, state: s)
        }
        s.steps.append(applied)
        return s
    }

    /// Menyalin seleksi aktif ke langkah yang boleh dibatasi ke area terpilih.
    static func attachingSelection(to step: EditStep, state: EditState) -> EditStep {
        guard step.isMaskable, let sel = state.selection, sel.hasContent else { return step }
        var copy = step
        copy.selection = sel
        return copy
    }

    /// Menempelkan coretan lalu objek mengambang menjadi langkah biasa.
    static func bakingLive(in state: EditState) -> EditState {
        var s = state
        if !s.livePaint.isEmpty {
            s.steps.append(EditStep.painting(s.livePaint))
            s.livePaint = []
        }
        if !s.liveObjects.isEmpty {
            s.steps.append(EditStep.baking(s.liveObjects))
            s.liveObjects = []
        }
        return s
    }

    var hasLiveItems: Bool {
        return !history.current.liveObjects.isEmpty || !history.current.livePaint.isEmpty
    }

    /// "Terapkan ke gambar": objek dan coretan menjadi bagian foto (masih bisa di-undo).
    func applyLiveToImage() {
        flushPendingObjects()
        if !hasLiveItems { return }
        commitState(EditorViewModel.bakingLive(in: history.current), label: L("Terapkan ke gambar"))
    }

    func commitState(_ newState: EditState, label: String) {
        history.push(newState, label: label)
        pending = nil
        didChangeState()
    }

    func undo() {
        flushPendingObjects()
        if history.undo() != nil { pending = nil; didChangeState() }
    }

    func redo() {
        flushPendingObjects()
        if history.redo() != nil { pending = nil; didChangeState() }
    }

    func jump(to index: Int) {
        flushPendingObjects()
        if history.jump(to: index) != nil { pending = nil; didChangeState() }
    }

    /// Kembali ke foto asli. Masih bisa di-undo.
    func resetAll() {
        flushPendingObjects()
        if history.current.isEmpty { return }
        commitState(EditState(), label: L("Reset"))
    }

    private func didChangeState() {
        pendingObjects = nil
        syncObjects()
        syncHistoryInfo()
        requestRender()
        requestSelectionOverlay(spec: nil)
        scheduleSave()
    }

    // MARK: Objek mengambang (teks, balon, stiker)

    private func syncObjects() {
        displayObjects = pendingObjects ?? history.current.liveObjects
    }

    func object(withID id: UUID) -> CanvasObject? {
        return displayObjects.first(where: { $0.id == id })
    }

    /// Mengubah objek tanpa mencatat riwayat (dipakai saat slider digeser).
    /// Panggil `commitPendingObjects` setelah selesai.
    func updateObject(id: UUID, _ change: (inout CanvasObject) -> Void) {
        var list = displayObjects
        guard let i = list.firstIndex(where: { $0.id == id }) else { return }
        change(&list[i])
        pendingObjects = list
        syncObjects()
    }

    /// Mencatat perubahan objek yang tertunda setelah jeda singkat. Dipakai untuk pemilih warna,
    /// yang terus mengirim perubahan dan tidak punya penanda "selesai".
    func commitPendingObjectsSoon(label: String) {
        objectCommitWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.commitPendingObjects(label: label)
        }
        objectCommitWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7, execute: work)
    }

    /// Mencatat perubahan objek yang tertunda sebagai satu tahap riwayat.
    func commitPendingObjects(label: String) {
        objectCommitWork?.cancel()
        objectCommitWork = nil
        guard let objects = pendingObjects else { return }
        pendingObjects = nil
        var s = history.current
        if s.liveObjects == objects {
            syncObjects()
            return
        }
        s.liveObjects = objects
        commitState(s, label: label)
    }

    /// Perubahan tertunda yang belum dicatat dicatat sekarang (mis. saat panel ditutup).
    func flushPendingObjects() {
        commitPendingObjects(label: L("Ubah objek"))
    }

    func commitObjects(_ objects: [CanvasObject], label: String) {
        pendingObjects = nil
        var s = history.current
        s.liveObjects = objects
        commitState(s, label: label)
    }

    func addObject(_ object: CanvasObject, label: String) {
        flushPendingObjects()
        var list = history.current.liveObjects
        list.append(object)
        commitObjects(list, label: label)
    }

    func deleteObject(id: UUID) {
        flushPendingObjects()
        let list = history.current.liveObjects.filter { $0.id != id }
        commitObjects(list, label: L("Hapus objek"))
    }

    /// Menggandakan objek; mengembalikan id salinan.
    func duplicateObject(id: UUID) -> UUID? {
        flushPendingObjects()
        var list = history.current.liveObjects
        guard let source = list.first(where: { $0.id == id }) else { return nil }
        var copy = source
        copy.id = UUID()
        copy.cx = min(1.0, source.cx + 0.05)
        copy.cy = min(1.0, source.cy + 0.05)
        list.append(copy)
        commitObjects(list, label: L("Gandakan objek"))
        return copy.id
    }

    func moveObjectToFront(id: UUID) {
        flushPendingObjects()
        var list = history.current.liveObjects
        guard let i = list.firstIndex(where: { $0.id == id }) else { return }
        if i == list.count - 1 { return }
        let item = list.remove(at: i)
        list.append(item)
        commitObjects(list, label: L("Ke depan"))
    }

    func moveObjectToBack(id: UUID) {
        flushPendingObjects()
        var list = history.current.liveObjects
        guard let i = list.firstIndex(where: { $0.id == id }) else { return }
        if i == 0 { return }
        let item = list.remove(at: i)
        list.insert(item, at: 0)
        commitObjects(list, label: L("Ke belakang"))
    }

    // MARK: Coretan kuas

    func addStroke(_ stroke: StrokeSpec) {
        flushPendingObjects()
        var s = history.current
        s.livePaint.append(stroke)
        commitState(s, label: L("Kuas"))
    }

    func clearLivePaint() {
        flushPendingObjects()
        if history.current.livePaint.isEmpty { return }
        var s = history.current
        s.livePaint = []
        commitState(s, label: L("Hapus coretan"))
    }

    // MARK: Seleksi

    var hasSelection: Bool {
        return history.current.selection?.hasContent ?? false
    }

    /// Menambah coretan ke seleksi. Coretan "hapus" mengurangi area. Bila seleksi sedang dibalik,
    /// jenis coretan ditukar supaya hasilnya sama dengan yang terlihat di layar.
    func addSelectionStroke(_ stroke: StrokeSpec) {
        flushPendingObjects()
        var s = history.current
        var sel = s.selection ?? SelectionSpec()
        let erasing = stroke.kind == StrokeKind.eraser
        if erasing && !sel.hasContent { return }
        var stored = stroke
        if sel.invert {
            stored.kind = erasing ? StrokeKind.color : StrokeKind.eraser
        }
        sel.strokes.append(stored)
        s.selection = sel
        commitState(s, label: erasing ? L("Hapus sebagian seleksi") : L("Tambah area seleksi"))
    }

    func invertSelection() {
        flushPendingObjects()
        var s = history.current
        guard var sel = s.selection, sel.hasContent else { return }
        sel.invert.toggle()
        s.selection = sel
        commitState(s, label: L("Balik seleksi"))
    }

    func clearSelection() {
        flushPendingObjects()
        if history.current.selection == nil { return }
        var s = history.current
        s.selection = nil
        commitState(s, label: L("Kosongkan seleksi"))
    }

    /// Pratinjau kelembutan tepi saat slider digeser (belum masuk riwayat).
    func previewSelectionFeather(_ value: Double) {
        guard var sel = history.current.selection, sel.hasContent else { return }
        sel.feather = fkClamp(value, 0, 1)
        requestSelectionOverlay(spec: sel)
    }

    /// Mencatat kelembutan tepi sebagai satu tahap riwayat.
    func commitSelectionFeather(_ value: Double) {
        flushPendingObjects()
        var s = history.current
        guard var sel = s.selection, sel.hasContent else { return }
        let v = fkClamp(value, 0, 1)
        if abs(sel.feather - v) < 0.001 { return }
        sel.feather = v
        s.selection = sel
        commitState(s, label: L("Haluskan tepi"))
    }

    /// Lapisan merah hanya dibuat selama panel Seleksi terbuka.
    func setSelectionOverlayVisible(_ visible: Bool) {
        overlayVisible = visible
        if visible {
            requestSelectionOverlay(spec: nil)
        } else {
            _ = overlayTokens.next()
            selectionOverlay = nil
        }
    }

    /// Membuat ulang lapisan seleksi di thread latar. `spec` nil = seleksi aktif di riwayat.
    private func requestSelectionOverlay(spec: SelectionSpec?) {
        if !overlayVisible { return }
        let chosen: SelectionSpec? = spec ?? history.current.selection
        guard let sel = chosen, sel.hasContent, let size = displayImage?.size,
              size.width > 1, size.height > 1 else {
            _ = overlayTokens.next()
            selectionOverlay = nil
            return
        }
        let longest = max(size.width, size.height)
        let factor: CGFloat = longest > 1024 ? 1024 / longest : 1.0
        let target = CGSize(width: (size.width * factor).rounded(), height: (size.height * factor).rounded())
        let token = overlayTokens.next()
        let counter = overlayTokens
        let assets = store.assetResolver(for: projectID)
        renderQueue.async { [weak self] in
            if counter.current() != token { return }
            let image = SelectionRenderer.overlayImage(for: sel, size: target, assets: assets,
                                                       context: RenderEngine.shared.context)
            DispatchQueue.main.async {
                guard let self = self else { return }
                if counter.current() != token { return }
                self.selectionOverlay = image
            }
        }
    }

    // MARK: Ukuran

    /// Perkiraan ukuran hasil akhir (piksel) pada resolusi penuh.
    var fullResolutionSize: CGSize {
        guard let image = displayImage, let d = doc, let b = base else { return CGSize.zero }
        let baseWidth = b.extent.width
        if baseWidth < 1 { return CGSize.zero }
        let factor = CGFloat(d.pixelWidth) / baseWidth
        return CGSize(width: (image.size.width * factor).rounded(),
                      height: (image.size.height * factor).rounded())
    }

    // MARK: Pratinjau sementara (slider)

    func setPending(_ step: EditStep?) {
        if let step = step {
            pending = EditorViewModel.attachingSelection(to: step, state: history.current)
        } else {
            pending = nil
        }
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
        let snapshot = d
        let store = self.store
        let thumbSource = displayImage?.cgImage
        DispatchQueue.global(qos: .utility).async {
            try? store.save(snapshot)
            if let cg = thumbSource {
                store.writeThumbnail(cgImage: cg, id: snapshot.id)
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
            let result: Result<URL, Error>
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
