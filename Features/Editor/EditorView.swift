import SwiftUI

enum EditorTool: Equatable {
    case none
    case adjust
    case effects
    case distort
    case crop
    case transform
    case text
    case bubble
    case sticker
    case photo
    case brush
    case selection
    case cutout
    case retouch
    case colorTools
}

/// Tombol alat pada bilah bawah.
struct ToolButton: View {
    let icon: String
    let title: String
    var highlighted: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 22))
                    .frame(height: 26)
                    .foregroundStyle(highlighted ? Color.accentColor : Color.primary)
                Text(title)
                    .font(.caption2)
                    .lineLimit(1)
            }
            .frame(minWidth: 62)
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
    }
}

struct EditorView: View {
    @StateObject private var vm: EditorViewModel
    @StateObject private var crop = CropSession()
    @State private var tool: EditorTool = EditorTool.none
    @State private var showHistory = false
    @State private var showExport = false
    @State private var showPhotoInfo = false
    @State private var selectedObjectID: UUID? = nil
    @State private var brush = BrushSettings()
    @State private var selectionBrush = EditorView.makeSelectionBrush()
    @State private var wandOn = false
    @State private var wandTolerance = 0.3
    @State private var retouch = RetouchSettings()

    /// Kuas awal untuk melukis seleksi: tepi agak lembut, tanpa tekanan.
    static func makeSelectionBrush() -> BrushSettings {
        var b = BrushSettings()
        b.kind = StrokeKind.color
        b.color = RGBAColor(r: 0.95, g: 0.2, b: 0.25)
        b.size = 0.06
        b.hardness = 0.7
        b.opacity = 1.0
        b.usePressure = false
        return b
    }

    init(projectID: UUID) {
        _vm = StateObject(wrappedValue: EditorViewModel(projectID: projectID))
    }

    // MARK: Keadaan alat

    private var objectKind: ObjectToolKind? {
        switch tool {
        case .text: return ObjectToolKind.text
        case .bubble: return ObjectToolKind.bubble
        case .sticker: return ObjectToolKind.sticker
        case .photo: return ObjectToolKind.photo
        default: return nil
        }
    }

    /// Zoom dan geser kanvas hanya saat alat tidak memakai sentuhan kanvas untuk hal lain.
    private var zoomAllowed: Bool {
        switch tool {
        case .none, .adjust, .effects, .distort, .brush, .selection, .cutout, .retouch, .colorTools:
            return true
        default:
            return false
        }
    }

    private func openObjectTool(_ newTool: EditorTool) {
        selectedObjectID = nil
        tool = newTool
    }

    private func closeObjectTool() {
        vm.flushPendingObjects()
        selectedObjectID = nil
        tool = EditorTool.none
    }

    // MARK: Bilah bawah

    private var bottomBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                ToolButton(icon: "crop", title: L("Potong")) {
                    if let size = vm.displayImage?.size {
                        crop.begin(imageSize: size)
                        tool = EditorTool.crop
                    }
                }
                ToolButton(icon: "aspectratio", title: L("Ubah")) {
                    tool = EditorTool.transform
                }
                ToolButton(icon: "selection.pin.in.out", title: L("Seleksi"), highlighted: vm.hasSelection) {
                    tool = EditorTool.selection
                }
                ToolButton(icon: "person.crop.circle.badge.minus", title: L("Potong latar")) {
                    tool = EditorTool.cutout
                }
                ToolButton(icon: "wand.and.stars", title: L("Efek")) {
                    tool = EditorTool.effects
                }
                ToolButton(icon: "slider.horizontal.3", title: L("Warna")) {
                    tool = EditorTool.adjust
                }
                ToolButton(icon: "chart.line.uptrend.xyaxis", title: L("Kurva")) {
                    tool = EditorTool.colorTools
                }
                ToolButton(icon: "arrow.up.left.and.arrow.down.right", title: L("Distorsi")) {
                    tool = EditorTool.distort
                }
                ToolButton(icon: "textformat", title: L("Teks")) {
                    openObjectTool(EditorTool.text)
                }
                ToolButton(icon: "bubble.left", title: L("Balon")) {
                    openObjectTool(EditorTool.bubble)
                }
                ToolButton(icon: "face.smiling", title: L("Stiker")) {
                    openObjectTool(EditorTool.sticker)
                }
                ToolButton(icon: "photo.badge.plus", title: L("Sisipkan")) {
                    openObjectTool(EditorTool.photo)
                }
                ToolButton(icon: "paintbrush.pointed", title: L("Kuas")) {
                    tool = EditorTool.brush
                }
                ToolButton(icon: "bandage", title: L("Retus")) {
                    tool = EditorTool.retouch
                }
                if vm.hasLiveItems {
                    ToolButton(icon: "checkmark.circle", title: L("Terapkan")) {
                        vm.applyLiveToImage()
                    }
                }
                ToolButton(icon: "rotate.left", title: L("Putar kiri")) {
                    vm.rotate90(clockwise: false)
                }
                ToolButton(icon: "rotate.right", title: L("Putar kanan")) {
                    vm.rotate90(clockwise: true)
                }
                ToolButton(icon: "arrow.left.and.right.righttriangle.left.righttriangle.right",
                           title: L("Cermin H")) {
                    vm.flip(horizontal: true)
                }
                ToolButton(icon: "arrow.up.and.down.righttriangle.up.righttriangle.down",
                           title: L("Cermin V")) {
                    vm.flip(horizontal: false)
                }
                ToolButton(icon: "arrow.counterclockwise", title: L("Reset")) {
                    vm.resetAll()
                }
                ToolButton(icon: "info.circle", title: L("Data foto")) {
                    showPhotoInfo = true
                }
            }
            .padding(.horizontal, 8)
        }
        .background(.bar)
    }

    @ViewBuilder
    private var bottomPanel: some View {
        switch tool {
        case .adjust:
            AdjustPanel(vm: vm) {
                tool = EditorTool.none
            }
        case .effects:
            EffectsPanel(vm: vm) {
                tool = EditorTool.none
            }
        case .distort:
            DistortPanel(vm: vm) {
                tool = EditorTool.none
            }
        case .crop:
            CropPanel(vm: vm, session: crop) {
                tool = EditorTool.none
            }
        case .transform:
            TransformPanel(vm: vm) {
                tool = EditorTool.none
            }
        case .text:
            ObjectsPanel(vm: vm, kind: ObjectToolKind.text, selectedID: $selectedObjectID) {
                closeObjectTool()
            }
        case .bubble:
            ObjectsPanel(vm: vm, kind: ObjectToolKind.bubble, selectedID: $selectedObjectID) {
                closeObjectTool()
            }
        case .sticker:
            ObjectsPanel(vm: vm, kind: ObjectToolKind.sticker, selectedID: $selectedObjectID) {
                closeObjectTool()
            }
        case .photo:
            ObjectsPanel(vm: vm, kind: ObjectToolKind.photo, selectedID: $selectedObjectID) {
                closeObjectTool()
            }
        case .brush:
            BrushPanel(vm: vm, brush: $brush) {
                tool = EditorTool.none
            }
        case .selection:
            SelectionPanel(vm: vm, brush: $selectionBrush, wandOn: $wandOn, wandTolerance: $wandTolerance) {
                tool = EditorTool.none
            }
        case .cutout:
            CutoutPanel(vm: vm, onRefine: {
                tool = EditorTool.selection
            }, onClose: {
                tool = EditorTool.none
            })
        case .retouch:
            RetouchPanel(vm: vm, settings: $retouch) {
                tool = EditorTool.none
            }
        case .colorTools:
            ColorToolsPanel(vm: vm) {
                tool = EditorTool.none
            }
        case .none:
            bottomBar
        }
    }

    // MARK: Kanvas

    private var canvas: some View {
        CanvasView(
            image: vm.displayImage,
            zoomEnabled: zoomAllowed,
            objects: vm.displayObjects,
            selectedID: selectedObjectID,
            objectsInteractive: objectKind != nil,
            objectsHidden: tool == EditorTool.crop || tool == EditorTool.transform,
            brushActive: tool == EditorTool.brush || tool == EditorTool.selection || tool == EditorTool.retouch,
            brush: activeBrush,
            selectionOverlay: vm.selectionOverlay,
            wandMode: (tool == EditorTool.selection && wandOn) || (tool == EditorTool.retouch && retouch.usesTap),
            assets: vm.assetResolver,
            markerPoint: (tool == EditorTool.retouch && retouch.mode == RetouchMode.clone) ? vm.cloneSource : nil,
            onSelect: { id in
                selectedObjectID = id
            },
            onObjectChange: { object, label in
                vm.updateObject(id: object.id) { current in
                    current = object
                }
                vm.commitPendingObjects(label: label)
            },
            onStroke: { stroke in
                if tool == EditorTool.selection {
                    vm.addSelectionStroke(stroke)
                } else if tool == EditorTool.retouch {
                    handleRetouchStroke(stroke)
                } else {
                    vm.addStroke(stroke)
                }
            },
            onWandTap: { point in
                if tool == EditorTool.retouch {
                    handleRetouchTap(point)
                } else {
                    vm.magicWand(at: point, tolerance: wandTolerance)
                }
            })
    }

    /// Kuas yang dipakai kanvas menurut alat yang aktif.
    private var activeBrush: BrushSettings {
        switch tool {
        case .selection: return selectionBrush
        case .retouch: return retouch.brush
        default: return brush
        }
    }

    /// Coretan jari pada alat Retus.
    private func handleRetouchStroke(_ stroke: StrokeSpec) {
        switch retouch.mode {
        case RetouchMode.clone:
            vm.addCloneStroke(stroke, strength: retouch.strength)
        case RetouchMode.history:
            vm.addHistoryStroke(stroke, sourceCount: retouch.historySourceCount, strength: retouch.strength)
        case RetouchMode.warp:
            vm.addWarpStroke(stroke, mode: retouch.warpMode, strength: retouch.warpStrength)
        case RetouchMode.redEye:
            break
        }
    }

    /// Ketukan pada alat Retus: memilih sumber klon atau memperbaiki mata merah.
    private func handleRetouchTap(_ point: CGPoint) {
        switch retouch.mode {
        case RetouchMode.clone:
            if retouch.pickingSource {
                vm.chooseCloneSource(point)
                retouch.pickingSource = false
            }
        case RetouchMode.redEye:
            vm.addRedEye(at: point, radius: retouch.redEyeRadius)
        case RetouchMode.history, RetouchMode.warp:
            break
        }
    }

    private var noticeBinding: Binding<Bool> {
        return Binding<Bool>(
            get: { return vm.noticeText != nil },
            set: { newValue in
                if !newValue { vm.noticeText = nil }
            })
    }

    /// Penanda kecil saat seleksi aktif tetapi panel Seleksi sedang tertutup.
    @ViewBuilder
    private var selectionBadge: some View {
        if vm.hasSelection && tool != EditorTool.selection {
            VStack {
                HStack {
                    Button {
                        tool = EditorTool.selection
                    } label: {
                        Label(L("Seleksi aktif"), systemImage: "selection.pin.in.out")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(.ultraThinMaterial)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }
                Spacer()
            }
            .padding(8)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Color(white: 0.09)
                canvas
                if tool == EditorTool.crop, let size = vm.displayImage?.size {
                    CropOverlay(session: crop, imageSize: size)
                }
                selectionBadge
                if vm.isBusy {
                    Color.black.opacity(0.35)
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(.white)
                }
                if vm.isLoading {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(.white)
                }
                if vm.loadFailed {
                    Text(L("Proyek ini tidak bisa dibuka."))
                        .foregroundStyle(Color.white)
                        .padding()
                }
            }
            bottomPanel
        }
        .navigationTitle(vm.projectName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                Button {
                    vm.undo()
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                }
                .disabled(!vm.canUndo)
                .accessibilityLabel(Text(L("Urungkan")))

                Button {
                    vm.redo()
                } label: {
                    Image(systemName: "arrow.uturn.forward")
                }
                .disabled(!vm.canRedo)
                .accessibilityLabel(Text(L("Ulangi")))

                Button {
                    vm.flushPendingObjects()
                    showHistory = true
                } label: {
                    Image(systemName: "clock.arrow.circlepath")
                }
                .accessibilityLabel(Text(L("Riwayat")))

                Button {
                    vm.flushPendingObjects()
                    showExport = true
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel(Text(L("Ekspor")))
            }
        }
        .onAppear {
            vm.load()
        }
        .onDisappear {
            vm.flushPendingObjects()
            vm.saveNow()
        }
        .onChange(of: vm.displayObjects) { objects in
            if let id = selectedObjectID, !objects.contains(where: { $0.id == id }) {
                selectedObjectID = nil
            }
        }
        .onChange(of: tool) { newTool in
            vm.setSelectionOverlayVisible(newTool == EditorTool.selection || newTool == EditorTool.cutout)
            if newTool != EditorTool.selection {
                wandOn = false
            }
            if newTool == EditorTool.retouch {
                retouch.pickingSource = (retouch.mode == RetouchMode.clone && vm.cloneSource == nil)
            } else {
                retouch.pickingSource = false
                vm.resetCloneSource()
            }
        }
        .alert(L("Info"), isPresented: noticeBinding) {
            Button(L("OK"), role: .cancel) { }
        } message: {
            Text(vm.noticeText ?? "")
        }
        .sheet(isPresented: $showHistory) {
            HistorySheet(vm: vm)
        }
        .sheet(isPresented: $showExport) {
            ExportSheet(vm: vm)
        }
        .sheet(isPresented: $showPhotoInfo) {
            PhotoInfoSheet(vm: vm)
        }
    }
}
