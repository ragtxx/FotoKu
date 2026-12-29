import SwiftUI

/// Alat di dalam panel Retus.
enum RetouchMode: Equatable {
    case clone      // salin bagian foto lain
    case history    // pulihkan ke keadaan sebelumnya
    case warp       // dorong, kembangkan, kempiskan
    case redEye     // perbaiki mata merah
}

/// Pilihan pengguna pada panel Retus.
struct RetouchSettings: Equatable {
    var mode: RetouchMode = RetouchMode.clone
    /// Diameter kuas, pecahan lebar foto.
    var size: Double = 0.06
    var hardness: Double = 0.6
    /// Kekuatan klon dan kuas riwayat.
    var strength: Double = 1.0
    var warpMode: WarpMode = WarpMode.push
    var warpStrength: Double = 0.8
    /// Jari-jari lingkaran mata merah, pecahan sisi terpendek foto.
    var redEyeRadius: Double = 0.04
    /// Klon: ketukan berikutnya memilih titik sumber, bukan melukis.
    var pickingSource: Bool = false
    /// Kuas riwayat: jumlah langkah pada keadaan sumber (0 = foto asli).
    var historySourceCount: Int = 0

    /// Kuas untuk kanvas. Hanya menentukan bentuk dan tampilan coretan sementara; hasilnya dihitung oleh langkahnya.
    var brush: BrushSettings {
        var b = BrushSettings()
        b.kind = StrokeKind.color
        b.color = RGBAColor(r: 1.0, g: 1.0, b: 1.0)
        b.size = size
        b.hardness = hardness
        b.opacity = 0.45
        b.usePressure = false
        return b
    }

    /// Mode saat ini memakai ketukan (bukan coretan) di kanvas.
    var usesTap: Bool {
        switch mode {
        case RetouchMode.clone: return pickingSource
        case RetouchMode.redEye: return true
        case RetouchMode.history, RetouchMode.warp: return false
        }
    }
}

/// Panel Retus: klon, kuas riwayat, warp, dan perbaikan mata merah.
struct RetouchPanel: View {
    @ObservedObject var vm: EditorViewModel
    @Binding var settings: RetouchSettings
    let onClose: () -> Void

    // MARK: Teks

    private var hint: String {
        switch settings.mode {
        case RetouchMode.clone:
            if settings.pickingSource || vm.cloneSource == nil {
                return L("Ketuk bagian foto yang ingin disalin.")
            }
            return L("Lukis di tempat lain untuk menempelkan hasil salinan.")
        case RetouchMode.history:
            if vm.historyPaintSources().isEmpty {
                return L("Tidak ada riwayat yang bisa dipakai (foto sudah dipotong, diputar, atau dicerminkan).")
            }
            return L("Lukis untuk mengembalikan bagian foto ke keadaan yang dipilih.")
        case RetouchMode.warp:
            switch settings.warpMode {
            case WarpMode.push: return L("Seret jari untuk mendorong bagian foto.")
            case WarpMode.grow: return L("Ketuk atau seret untuk membesarkan bagian foto.")
            case WarpMode.shrink: return L("Ketuk atau seret untuk mengecilkan bagian foto.")
            }
        case RetouchMode.redEye:
            return L("Ketuk mata yang merah. Atur ukuran lingkaran dengan penggeser.")
        }
    }

    // MARK: Pilihan mode

    private func select(_ mode: RetouchMode) {
        settings.mode = mode
        settings.pickingSource = (mode == RetouchMode.clone && vm.cloneSource == nil)
        if mode == RetouchMode.history {
            ensureHistorySource()
        }
    }

    /// Bila sumber riwayat yang dipilih tidak sah lagi, pakai yang pertama dari daftar.
    private func ensureHistorySource() {
        let sources = vm.historyPaintSources()
        if sources.isEmpty { return }
        if !sources.contains(where: { $0.count == settings.historySourceCount }) {
            settings.historySourceCount = sources[0].count
        }
    }

    private var modeRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ChipButton(title: L("Klon"), icon: "doc.on.doc", active: settings.mode == RetouchMode.clone) {
                    select(RetouchMode.clone)
                }
                ChipButton(title: L("Riwayat"), icon: "clock.arrow.circlepath",
                           active: settings.mode == RetouchMode.history) {
                    select(RetouchMode.history)
                }
                ChipButton(title: L("Warp"), icon: "hand.draw", active: settings.mode == RetouchMode.warp) {
                    select(RetouchMode.warp)
                }
                ChipButton(title: L("Mata merah"), icon: "eye", active: settings.mode == RetouchMode.redEye) {
                    select(RetouchMode.redEye)
                }
            }
            .padding(.horizontal, 12)
        }
    }

    // MARK: Pengaturan per mode

    private var cloneRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ChipButton(title: L("Pilih sumber"), icon: "scope", active: settings.pickingSource) {
                    settings.pickingSource = true
                }
            }
            .padding(.horizontal, 12)
        }
    }

    private var historyRow: some View {
        let sources = vm.historyPaintSources()
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Text(L("Pulihkan dari:"))
                    .font(.footnote)
                    .foregroundStyle(Color.secondary)
                ForEach(sources) { source in
                    ChipButton(title: source.title, active: settings.historySourceCount == source.count) {
                        settings.historySourceCount = source.count
                    }
                }
            }
            .padding(.horizontal, 12)
        }
    }

    private var warpRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ChipButton(title: L("Dorong"), icon: "hand.point.up.left",
                           active: settings.warpMode == WarpMode.push) {
                    settings.warpMode = WarpMode.push
                }
                ChipButton(title: L("Kembang"), icon: "arrow.up.left.and.arrow.down.right",
                           active: settings.warpMode == WarpMode.grow) {
                    settings.warpMode = WarpMode.grow
                }
                ChipButton(title: L("Kempis"), icon: "arrow.down.right.and.arrow.up.left",
                           active: settings.warpMode == WarpMode.shrink) {
                    settings.warpMode = WarpMode.shrink
                }
            }
            .padding(.horizontal, 12)
        }
    }

    private var strengthBinding: Binding<Double> {
        return Binding<Double>(
            get: {
                if settings.mode == RetouchMode.warp { return settings.warpStrength }
                return settings.strength
            },
            set: { newValue in
                if settings.mode == RetouchMode.warp {
                    settings.warpStrength = newValue
                } else {
                    settings.strength = newValue
                }
            })
    }

    @ViewBuilder
    private var controls: some View {
        switch settings.mode {
        case RetouchMode.clone:
            cloneRow
            SliderRow(title: L("Ukuran"), value: $settings.size, range: 0.01...0.25)
            SliderRow(title: L("Kekerasan"), value: $settings.hardness, range: 0.0...1.0)
            SliderRow(title: L("Kekuatan"), value: strengthBinding, range: 0.05...1.0)
        case RetouchMode.history:
            historyRow
            SliderRow(title: L("Ukuran"), value: $settings.size, range: 0.01...0.25)
            SliderRow(title: L("Kekerasan"), value: $settings.hardness, range: 0.0...1.0)
            SliderRow(title: L("Kekuatan"), value: strengthBinding, range: 0.05...1.0)
        case RetouchMode.warp:
            warpRow
            SliderRow(title: L("Ukuran"), value: $settings.size, range: 0.03...0.4)
            SliderRow(title: L("Kekuatan"), value: strengthBinding, range: 0.05...1.0)
        case RetouchMode.redEye:
            SliderRow(title: L("Ukuran mata"), value: $settings.redEyeRadius, range: 0.01...0.12)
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
            controls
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
            ensureHistorySource()
        }
        .onChange(of: vm.state.steps.count) { _ in
            ensureHistorySource()
        }
    }
}
