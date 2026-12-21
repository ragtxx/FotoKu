import SwiftUI

/// Panel kuas: kuas warna, kuas abu-abu, dan penghapus.
struct BrushPanel: View {
    @ObservedObject var vm: EditorViewModel
    @Binding var brush: BrushSettings
    let onClose: () -> Void

    private func kindTitle(_ kind: StrokeKind) -> String {
        switch kind {
        case .color: return L("Kuas warna")
        case .gray: return L("Kuas abu-abu")
        case .eraser: return L("Penghapus")
        }
    }

    private func kindIcon(_ kind: StrokeKind) -> String {
        switch kind {
        case .color: return "paintbrush.pointed.fill"
        case .gray: return "paintbrush.pointed"
        case .eraser: return "eraser.fill"
        }
    }

    private var kindRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach([StrokeKind.color, StrokeKind.gray, StrokeKind.eraser], id: \.self) { kind in
                    ChipButton(title: kindTitle(kind), icon: kindIcon(kind), active: brush.kind == kind) {
                        brush.kind = kind
                    }
                }
                ChipButton(title: L("Tekanan"), icon: "hand.point.up.left", active: brush.usePressure) {
                    brush.usePressure.toggle()
                }
            }
            .padding(.horizontal, 12)
        }
    }

    private var hasPaint: Bool {
        return !vm.state.livePaint.isEmpty
    }

    private var actionRow: some View {
        HStack(spacing: 8) {
            ChipButton(title: L("Hapus coretan"), icon: "trash", destructive: true) {
                vm.clearLivePaint()
            }
            .disabled(!hasPaint)
            .opacity(hasPaint ? 1.0 : 0.4)
            ChipButton(title: L("Terapkan ke gambar"), icon: "checkmark.circle") {
                vm.applyLiveToImage()
            }
            .disabled(!hasPaint)
            .opacity(hasPaint ? 1.0 : 0.4)
            Spacer()
            Button(L("Selesai")) {
                onClose()
            }
            .font(.body.weight(.semibold))
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }

    var body: some View {
        VStack(spacing: 8) {
            kindRow
            SliderRow(title: L("Ukuran"), value: $brush.size, range: 0.005...0.2)
            SliderRow(title: L("Kekerasan"), value: $brush.hardness, range: 0.0...1.0)
            SliderRow(title: L("Opasitas"), value: $brush.opacity, range: 0.05...1.0)
            if brush.kind == StrokeKind.color {
                ColorRow(title: L("Warna"), color: $brush.color, keepsAlpha: false)
            }
            actionRow
        }
        .padding(.top, 8)
        .background(.ultraThinMaterial)
    }
}
