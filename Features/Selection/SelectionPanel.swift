import SwiftUI

/// Panel seleksi: melukis area terpilih dengan jari, memilih subjek otomatis, atau memakai tongkat ajaib.
/// Setelah selesai, seleksi tetap aktif dan warna, efek, dan distorsi berikutnya hanya berlaku di area itu
/// (sampai dikosongkan).
struct SelectionPanel: View {
    @ObservedObject var vm: EditorViewModel
    @Binding var brush: BrushSettings
    @Binding var wandOn: Bool
    @Binding var wandTolerance: Double
    let onClose: () -> Void

    @State private var feather: Double = 0

    private var isErasing: Bool {
        return brush.kind == StrokeKind.eraser
    }

    private var hint: String {
        if wandOn {
            return L("Ketuk bagian foto yang ingin dipilih.")
        }
        if vm.hasSelection {
            return L("Efek dan warna hanya berlaku di area terpilih.")
        }
        return L("Belum ada area. Lukis dengan jari.")
    }

    private var featherBinding: Binding<Double> {
        return Binding<Double>(
            get: { return feather },
            set: { newValue in
                feather = newValue
                vm.previewSelectionFeather(newValue)
            })
    }

    private var modeRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ChipButton(title: L("Lukis area"), icon: "paintbrush.pointed.fill", active: !isErasing && !wandOn) {
                    wandOn = false
                    brush.kind = StrokeKind.color
                }
                ChipButton(title: L("Hapus sebagian"), icon: "eraser.fill", active: isErasing && !wandOn) {
                    wandOn = false
                    brush.kind = StrokeKind.eraser
                }
                ChipButton(title: L("Tongkat ajaib"), icon: "hand.tap", active: wandOn) {
                    wandOn.toggle()
                }
                ChipButton(title: L("Subjek otomatis"), icon: "person.crop.rectangle") {
                    vm.selectSubjectAutomatically()
                }
                ChipButton(title: L("Balik"), icon: "circle.lefthalf.filled") {
                    vm.invertSelection()
                }
                .disabled(!vm.hasSelection)
                .opacity(vm.hasSelection ? 1.0 : 0.4)
                ChipButton(title: L("Kosongkan"), icon: "trash", destructive: true) {
                    vm.clearSelection()
                }
                .disabled(!vm.hasSelection)
                .opacity(vm.hasSelection ? 1.0 : 0.4)
            }
            .padding(.horizontal, 12)
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            Text(hint)
                .font(.footnote)
                .foregroundStyle(Color.secondary)
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
            modeRow
            if wandOn {
                SliderRow(title: L("Toleransi"), value: $wandTolerance, range: 0.0...1.0)
            } else {
                SliderRow(title: L("Ukuran"), value: $brush.size, range: 0.01...0.25)
                SliderRow(title: L("Kekerasan"), value: $brush.hardness, range: 0.0...1.0)
            }
            SliderRow(title: L("Haluskan tepi"), value: featherBinding, range: 0.0...1.0,
                      onEditingChanged: { editing in
                          if !editing {
                              vm.commitSelectionFeather(feather)
                          }
                      })
            HStack {
                Spacer()
                Button(L("Selesai")) {
                    onClose()
                }
                .font(.body.weight(.semibold))
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 6)
        }
        .padding(.top, 8)
        .background(.ultraThinMaterial)
        .onAppear {
            feather = vm.state.selection?.feather ?? 0
        }
        .onChange(of: vm.state.selection?.feather ?? 0) { newValue in
            feather = newValue
        }
    }
}
