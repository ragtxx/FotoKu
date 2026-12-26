import SwiftUI

/// Panel potong latar: pilih subjek (otomatis atau lewat alat Seleksi), hapus latar, beri warna latar,
/// dan simpan hasilnya ke album Cutouts untuk dipakai ulang.
struct CutoutPanel: View {
    @ObservedObject var vm: EditorViewModel
    let onRefine: () -> Void
    let onClose: () -> Void

    @State private var background: RGBAColor = RGBAColor.white

    private var hint: String {
        if vm.hasSelection {
            return L("Area merah akan dipertahankan. Rapikan dulu bila perlu, lalu hapus latar.")
        }
        return L("Pilih subjek dulu: otomatis, atau lewat Rapikan seleksi. Ekspor PNG agar latar tetap transparan.")
    }

    private var actionRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ChipButton(title: L("Subjek otomatis"), icon: "person.crop.rectangle") {
                    vm.selectSubjectAutomatically()
                }
                ChipButton(title: L("Rapikan seleksi"), icon: "paintbrush.pointed") {
                    onRefine()
                }
                ChipButton(title: L("Hapus latar"), icon: "scissors", active: false) {
                    vm.applyCutout(keepSelected: true)
                }
                .disabled(!vm.hasSelection)
                .opacity(vm.hasSelection ? 1.0 : 0.4)
                ChipButton(title: L("Hapus area terpilih"), icon: "eraser") {
                    vm.applyCutout(keepSelected: false)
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
            actionRow
            ColorRow(title: L("Warna latar"), color: $background, keepsAlpha: false)
            HStack(spacing: 8) {
                ChipButton(title: L("Pakai warna latar"), icon: "square.fill") {
                    vm.fillBackground(background)
                }
                ChipButton(title: L("Simpan ke Cutouts"), icon: "square.and.arrow.down") {
                    vm.saveCutoutToAlbum()
                }
                Spacer()
                Button(L("Selesai")) {
                    onClose()
                }
                .font(.body.weight(.semibold))
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 6)
        }
        .padding(.top, 8)
        .background(.ultraThinMaterial)
    }
}
