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

/// Cara menggabungkan mask baru (subjek otomatis, tongkat ajaib) dengan seleksi yang sudah ada.
enum SelectionCombine {
    case replace
    case add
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
    /// Pekerjaan berat sedang berjalan (pilih subjek, tongkat ajaib, simpan potongan): sentuhan diblokir.
    @Published var isBusy = false
    /// Pesan singkat untuk pengguna (ditampilkan sebagai peringatan).
    @Published var noticeText: String? = nil
    /// Titik sumber klon yang ditandai di kanvas (0...1, y ke bawah); nil = belum dipilih.
    @Published var cloneSource: CGPoint? = nil
    /// Selisih sumber - tujuan klon (0...1). Ditetapkan pada coretan pertama dan dipakai terus ("sejajar").
    var cloneOffset: CGPoint? = nil

    private(set) var doc: ProjectDocument?
    private var history = HistoryStack(initial: EditState(), label: "Foto asli")
    private var base: CIImage?
    private var pending: EditStep?
    /// Ukuran pratinjau terakhir yang dirender tanpa langkah sementara (slider). Dipakai untuk
    /// menghitung ukuran hasil akhir, supaya pratinjau yang belum diterapkan tidak ikut terhitung.
    private var committedPreviewSize: CGSize? = nil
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
        } else if step.kind == StepKind.cutout {
            // Seleksi sudah terpakai oleh pemotongan.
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

    // MARK: Subjek otomatis dan tongkat ajaib

    /// Memilih subjek utama foto dengan Vision. Hasilnya menggantikan seleksi yang ada.
    func selectSubjectAutomatically() {
        flushPendingObjects()
        guard let cg = displayImage?.cgImage, !isBusy else { return }
        isBusy = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var found: GrayMask? = nil
            do {
                found = try SubjectMasker.subjectMask(for: cg)
            } catch {
                found = nil
            }
            let result = found
            DispatchQueue.main.async {
                guard let self = self else { return }
                guard let mask = result else {
                    self.isBusy = false
                    self.noticeText = L("Subjek tidak ditemukan. Coba lukis areanya dengan jari atau pakai tongkat ajaib.")
                    return
                }
                self.applySelectionMask(mask, combine: SelectionCombine.replace, label: L("Subjek otomatis"))
            }
        }
    }

    /// Tongkat ajaib: menambah area yang warnanya mirip titik ketukan (`point` 0...1, y ke bawah).
    func magicWand(at point: CGPoint, tolerance: Double) {
        flushPendingObjects()
        guard let cg = displayImage?.cgImage, !isBusy else { return }
        let w = cg.width
        let h = cg.height
        let seedX = Int(point.x * CGFloat(w))
        let seedY = Int(point.y * CGFloat(h))
        isBusy = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var found: GrayMask? = nil
            if let rgba = MaskCodec.rgbaBytes(of: cg) {
                found = MagicWand.select(rgba: rgba, width: w, height: h, seedX: seedX, seedY: seedY,
                                         tolerance: tolerance)
            }
            let result = found
            DispatchQueue.main.async {
                guard let self = self else { return }
                guard let mask = result else {
                    self.isBusy = false
                    return
                }
                self.applySelectionMask(mask, combine: SelectionCombine.add, label: L("Tongkat ajaib"))
            }
        }
    }

    /// Menyimpan mask baru (8-bit, 255 = terpilih) sebagai aset proyek lalu memasangnya sebagai seleksi.
    /// Untuk `.add`, seleksi lama diratakan dulu lalu digabung dengan mask baru.
    func applySelectionMask(_ mask: GrayMask, combine: SelectionCombine, label: String) {
        flushPendingObjects()
        isBusy = true
        let current = history.current.selection
        let id = projectID
        let store = self.store
        let assets = store.assetResolver(for: projectID)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var merged = mask
            if combine == SelectionCombine.add, let cur = current, cur.hasContent,
               let old = SelectionRenderer.flattenedMask(cur, width: mask.width, height: mask.height, assets: assets),
               let joined = MaskCodec.union(old, mask) {
                merged = joined
            }
            var savedName: String? = nil
            if let png = MaskCodec.pngData(from: merged) {
                let candidate = "mask-" + UUID().uuidString + ".png"
                if (try? store.saveAsset(png, named: candidate, for: id)) != nil {
                    savedName = candidate
                }
            }
            let name = savedName
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.isBusy = false
                guard let maskName = name else {
                    self.noticeText = L("Seleksi tidak bisa disimpan.")
                    return
                }
                var next = self.history.current
                var spec = SelectionSpec()
                spec.baseMaskID = maskName
                spec.feather = current?.feather ?? 0
                next.selection = spec
                self.commitState(next, label: label)
            }
        }
    }

    // MARK: Potong latar

    /// Hapus latar (`keepSelected` true: area terpilih dipertahankan) atau hapus area terpilih
    /// (false: area terpilih dibuat transparan). Seleksi terpakai habis.
    func applyCutout(keepSelected: Bool) {
        flushPendingObjects()
        guard var sel = history.current.selection, sel.hasContent else { return }
        if !keepSelected {
            sel.invert.toggle()
        }
        commit(EditStep.cuttingOut(keeping: sel),
               label: keepSelected ? L("Hapus latar") : L("Hapus area terpilih"))
    }

    /// Mengisi area transparan dengan warna.
    func fillBackground(_ color: RGBAColor) {
        flushPendingObjects()
        commit(EditStep.fillingBackground(color), label: L("Warna latar"))
    }

    /// Menyimpan hasil saat ini (dipangkas ke bagian yang terlihat) ke album Cutouts.
    func saveCutoutToAlbum() {
        flushPendingObjects()
        guard let d = doc, !isBusy else { return }
        var snapshot = d
        snapshot.state = history.current
        let preview = displayImage?.cgImage
        let store = self.store
        isBusy = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var message = L("Potongan tidak bisa disimpan.")
            do {
                var image = try Exporter.renderFull(doc: snapshot, store: store)
                if let p = preview, let box = MaskCodec.opaqueBounds(of: p) {
                    image = Exporter.cropped(image, toNormalized: box, padding: 0.01)
                }
                image = Exporter.fitted(image, maxPixel: 2048)
                let png = try Exporter.pngData(of: image)
                let thumb = Exporter.thumbnailPNG(of: image, maxPixel: 256)
                try CutoutStore.shared.save(pngData: png, thumbnailPNG: thumb)
                message = L("Potongan disimpan di album Cutouts.")
            } catch {
                message = L("Potongan tidak bisa disimpan.")
            }
            let text = message
            DispatchQueue.main.async {
                self?.isBusy = false
                self?.noticeText = text
            }
        }
    }

    // MARK: Foto sisipan

    /// Pencari berkas aset proyek ini (untuk menggambar foto sisipan di lapisan objek).
    var assetResolver: AssetResolver {
        return store.assetResolver(for: projectID)
    }

    /// Menyisipkan foto dari berkas (pilihan album atau potongan Cutouts) sebagai objek gambar di
    /// tengah kanvas. Berkas disalin ke assets/ proyek (diperkecil maksimum 2048 px) dan berkas
    /// sementara hasil pilihan album dihapus. `completion` menerima id objek baru, atau nil bila gagal.
    func insertImage(from url: URL, completion: @escaping (UUID?) -> Void) {
        flushPendingObjects()
        if isBusy {
            completion(nil)
            return
        }
        let store = self.store
        let projectID = self.projectID
        var canvasAspect = 1.0
        if let size = displayImage?.size, size.width > 1 {
            canvasAspect = Double(size.height / size.width)
        }
        let aspectOfCanvas = canvasAspect
        isBusy = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var spec: ImageSpec? = nil
            if let prepared = ImageAssets.prepare(url: url, maxPixel: 2048) {
                let name = "photo-" + UUID().uuidString + "." + prepared.fileExtension
                if (try? store.saveAsset(prepared.data, named: name, for: projectID)) != nil {
                    var made = ImageSpec(assetID: name)
                    made.aspect = prepared.aspect
                    made.widthFraction = ImageAssets.defaultWidthFraction(aspect: prepared.aspect,
                                                                          canvasAspect: aspectOfCanvas)
                    spec = made
                }
            }
            // Hanya folder sementara buatan pemilih foto yang dihapus, bukan berkas album Cutouts.
            let folder = url.deletingLastPathComponent()
            if folder.lastPathComponent.hasPrefix("picked-") {
                try? FileManager.default.removeItem(at: folder)
            }
            let result = spec
            DispatchQueue.main.async {
                guard let self = self else {
                    completion(nil)
                    return
                }
                self.isBusy = false
                guard let made = result else {
                    self.noticeText = L("Foto tidak bisa disisipkan. Coba foto lain.")
                    completion(nil)
                    return
                }
                var object = CanvasObject(type: ObjectType.image)
                object.image = made
                object.cx = 0.5
                object.cy = 0.5
                self.addObject(object, label: L("Sisipkan foto"))
                completion(object.id)
            }
        }
    }

    // MARK: Ukuran

    /// Perkiraan ukuran hasil akhir (piksel) pada resolusi penuh, tanpa pratinjau sementara.
    var fullResolutionSize: CGSize {
        guard let d = doc, let b = base else { return CGSize.zero }
        guard let size = committedPreviewSize ?? displayImage?.size else { return CGSize.zero }
        let baseWidth = b.extent.width
        if baseWidth < 1 { return CGSize.zero }
        let factor = CGFloat(d.pixelWidth) / baseWidth
        return CGSize(width: (size.width * factor).rounded(),
                      height: (size.height * factor).rounded())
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
                if pend == nil { self.committedPreviewSize = image.size }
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

    /// Menghapus lokasi yang tercatat di proyek (dipanggil setelah geotag dihapus dari foto asli).
    func clearRecordedLocation() {
        guard var d = doc else { return }
        d.latitude = nil
        d.longitude = nil
        doc = d
        saveNow()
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
