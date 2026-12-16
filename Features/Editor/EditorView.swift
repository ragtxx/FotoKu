import SwiftUI

enum EditorTool {
    case none
    case adjust
    case effects
    case distort
    case crop
}

/// Tombol alat pada bilah bawah.
struct ToolButton: View {
    let icon: String
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 22))
                    .frame(height: 26)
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
    @State private var tool: EditorTool = .none
    @State private var showHistory = false
    @State private var showExport = false

    init(projectID: UUID) {
        _vm = StateObject(wrappedValue: EditorViewModel(projectID: projectID))
    }

    private var bottomBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                ToolButton(icon: "crop", title: L("Potong")) {
                    if let size = vm.displayImage?.size {
                        crop.begin(imageSize: size)
                        tool = .crop
                    }
                }
                ToolButton(icon: "wand.and.stars", title: L("Efek")) {
                    tool = .effects
                }
                ToolButton(icon: "slider.horizontal.3", title: L("Warna")) {
                    tool = .adjust
                }
                ToolButton(icon: "arrow.up.left.and.arrow.down.right", title: L("Distorsi")) {
                    tool = .distort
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
            }
            .padding(.horizontal, 8)
        }
        .background(.bar)
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Color(white: 0.09)
                CanvasView(image: vm.displayImage, zoomEnabled: tool != .crop)
                if tool == .crop, let size = vm.displayImage?.size {
                    CropOverlay(session: crop, imageSize: size)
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
            if tool == .adjust {
                AdjustPanel(vm: vm) {
                    tool = .none
                }
            } else if tool == .effects {
                EffectsPanel(vm: vm) {
                    tool = .none
                }
            } else if tool == .distort {
                DistortPanel(vm: vm) {
                    tool = .none
                }
            } else if tool == .crop {
                CropPanel(vm: vm, session: crop) {
                    tool = .none
                }
            } else {
                bottomBar
            }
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
                    showHistory = true
                } label: {
                    Image(systemName: "clock.arrow.circlepath")
                }
                .accessibilityLabel(Text(L("Riwayat")))

                Button {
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
            vm.saveNow()
        }
        .sheet(isPresented: $showHistory) {
            HistorySheet(vm: vm)
        }
        .sheet(isPresented: $showExport) {
            ExportSheet(vm: vm)
        }
    }
}
