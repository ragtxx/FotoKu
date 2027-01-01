import SwiftUI

enum TransformMode {
    case rotate
    case resize
    case border
    case perspective
    case stretch
    case scaleRotate
    case frame
}

/// Panel "Ubah": putar bebas, ubah ukuran (lebar dan tinggi), perluas tepi, perspektif,
/// regang, skala dan putar isi foto, serta bingkai polos dan sudut membulat.
struct TransformPanel: View {
    @ObservedObject var vm: EditorViewModel
    let onClose: () -> Void

    @State private var mode: TransformMode = TransformMode.rotate
    @State private var rotate = RotateFreeParams()
    @State private var border = BorderParams()
    @State private var perspective = PerspectiveParams()
    @State private var place = ScaleRotateParams()
    @State private var frameStyle = FrameParams()
    @State private var borderLinked = true
    @State private var newWidth = 0
    @State private var newHeight = 0
    @State private var lockAspect = true
    @State private var loaded = false
    @FocusState private var sizeFocused: Bool
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    private static let maxSide = 16000

    // MARK: Pratinjau

    private func refreshPreview() {
        switch mode {
        case .rotate:
            if abs(rotate.angle) < 0.05 {
                vm.setPending(nil)
            } else {
                vm.setPending(EditStep.rotatingFree(rotate))
            }
        case .border:
            vm.setPending(EditStep.adding(border: border))
        case .resize:
            vm.setPending(nil)
        case .perspective:
            if perspective.isIdentity {
                vm.setPending(nil)
            } else {
                vm.setPending(EditStep.changingPerspective(perspective))
            }
        case .stretch, .scaleRotate:
            if place.isIdentity {
                vm.setPending(nil)
            } else {
                vm.setPending(EditStep.scalingAndRotating(place))
            }
        case .frame:
            if frameStyle.isIdentity {
                vm.setPending(nil)
            } else {
                vm.setPending(EditStep.framing(frameStyle))
            }
        }
    }

    private func loadSize() {
        let size = vm.fullResolutionSize
        newWidth = Int(size.width)
        newHeight = Int(size.height)
    }

    // MARK: Bindings

    private var angleBinding: Binding<Double> {
        return Binding<Double>(
            get: { return rotate.angle },
            set: { v in
                rotate.angle = v
                refreshPreview()
            })
    }

    private var expandBinding: Binding<Bool> {
        return Binding<Bool>(
            get: { return rotate.expand },
            set: { v in
                rotate.expand = v
                refreshPreview()
            })
    }

    private var rotateFillBinding: Binding<RGBAColor> {
        return Binding<RGBAColor>(
            get: { return rotate.fill },
            set: { v in
                rotate.fill = v
                refreshPreview()
            })
    }

    private var borderColorBinding: Binding<RGBAColor> {
        return Binding<RGBAColor>(
            get: { return border.color },
            set: { v in
                border.color = v
                refreshPreview()
            })
    }

    private func perspectiveBinding(_ keyPath: WritableKeyPath<PerspectiveParams, Double>) -> Binding<Double> {
        return Binding<Double>(
            get: { return perspective[keyPath: keyPath] },
            set: { v in
                perspective[keyPath: keyPath] = v
                refreshPreview()
            })
    }

    private var autoCropBinding: Binding<Bool> {
        return Binding<Bool>(
            get: { return perspective.autoCrop },
            set: { v in
                perspective.autoCrop = v
                refreshPreview()
            })
    }

    private func frameBinding(_ keyPath: WritableKeyPath<FrameParams, Double>) -> Binding<Double> {
        return Binding<Double>(
            get: { return frameStyle[keyPath: keyPath] },
            set: { v in
                frameStyle[keyPath: keyPath] = v
                refreshPreview()
            })
    }

    private var frameColorBinding: Binding<RGBAColor> {
        return Binding<RGBAColor>(
            get: { return frameStyle.color },
            set: { v in
                frameStyle.color = v
                refreshPreview()
            })
    }

    private func placeBinding(_ keyPath: WritableKeyPath<ScaleRotateParams, Double>) -> Binding<Double> {
        return Binding<Double>(
            get: { return place[keyPath: keyPath] },
            set: { v in
                place[keyPath: keyPath] = v
                refreshPreview()
            })
    }

    private func borderBinding(_ keyPath: WritableKeyPath<BorderParams, Double>) -> Binding<Double> {
        return Binding<Double>(
            get: { return border[keyPath: keyPath] },
            set: { v in
                if borderLinked {
                    border.left = v
                    border.top = v
                    border.right = v
                    border.bottom = v
                } else {
                    border[keyPath: keyPath] = v
                }
                refreshPreview()
            })
    }

    private var widthBinding: Binding<String> {
        return Binding<String>(
            get: { return String(newWidth) },
            set: { text in
                let digits = text.filter { $0.isNumber }
                let value = min(max(Int(digits) ?? 0, 0), TransformPanel.maxSide)
                newWidth = value
                let base = vm.fullResolutionSize
                if lockAspect && base.width > 0 {
                    let h = Double(value) * Double(base.height) / Double(base.width)
                    newHeight = min(max(Int(h.rounded()), 1), TransformPanel.maxSide)
                }
            })
    }

    private var heightBinding: Binding<String> {
        return Binding<String>(
            get: { return String(newHeight) },
            set: { text in
                let digits = text.filter { $0.isNumber }
                let value = min(max(Int(digits) ?? 0, 0), TransformPanel.maxSide)
                newHeight = value
                let base = vm.fullResolutionSize
                if lockAspect && base.height > 0 {
                    let w = Double(value) * Double(base.width) / Double(base.height)
                    newWidth = min(max(Int(w.rounded()), 1), TransformPanel.maxSide)
                }
            })
    }

    // MARK: Aksi

    private func setPercent(_ percent: Double) {
        let base = vm.fullResolutionSize
        let w = Int((Double(base.width) * percent / 100.0).rounded())
        let h = Int((Double(base.height) * percent / 100.0).rounded())
        newWidth = min(max(w, 1), TransformPanel.maxSide)
        newHeight = min(max(h, 1), TransformPanel.maxSide)
    }

    private func changeMode(_ newMode: TransformMode) {
        if mode == newMode { return }
        mode = newMode
        if newMode == TransformMode.resize {
            loadSize()
        }
        refreshPreview()
    }

    private func cancel() {
        vm.setPending(nil)
        onClose()
    }

    private func apply() {
        switch mode {
        case .rotate:
            if abs(rotate.angle) >= 0.05 {
                vm.commit(EditStep.rotatingFree(rotate), label: L("Putar bebas"))
            } else {
                vm.setPending(nil)
            }
        case .border:
            vm.commit(EditStep.adding(border: border), label: L("Perluas tepi"))
        case .resize:
            applyResize()
        case .perspective:
            if perspective.isIdentity {
                vm.setPending(nil)
            } else {
                vm.commit(EditStep.changingPerspective(perspective), label: L("Perspektif"))
            }
        case .stretch, .scaleRotate:
            if place.isIdentity {
                vm.setPending(nil)
            } else {
                let label = mode == TransformMode.stretch ? L("Regang") : L("Skala dan putar")
                vm.commit(EditStep.scalingAndRotating(place), label: label)
            }
        case .frame:
            if frameStyle.isIdentity {
                vm.setPending(nil)
            } else {
                vm.commit(EditStep.framing(frameStyle), label: L("Bingkai polos"))
            }
        }
        onClose()
    }

    private func applyResize() {
        let base = vm.fullResolutionSize
        if base.width < 1 || base.height < 1 || newWidth < 1 || newHeight < 1 {
            vm.setPending(nil)
            return
        }
        let sx = Double(newWidth) / Double(base.width)
        let sy = Double(newHeight) / Double(base.height)
        if abs(sx - 1.0) < 0.0005 && abs(sy - 1.0) < 0.0005 {
            vm.setPending(nil)
            return
        }
        vm.commit(EditStep.resizing(ResizeParams(sx: sx, sy: sy)), label: L("Ubah ukuran"))
    }

    private func quarterTurn(_ turns: Int, label: String) {
        vm.setPending(nil)
        vm.commit(EditStep.rotating90(turns), label: label)
        rotate = RotateFreeParams()
    }

    // MARK: Tampilan

    private var modePicker: some View {
        HStack(spacing: 8) {
            ChipButton(title: L("Putar bebas"), icon: "rotate.right", active: mode == TransformMode.rotate) {
                changeMode(TransformMode.rotate)
            }
            ChipButton(title: L("Ubah ukuran"), icon: "arrow.up.left.and.arrow.down.right",
                       active: mode == TransformMode.resize) {
                changeMode(TransformMode.resize)
            }
            ChipButton(title: L("Perluas tepi"), icon: "square.dashed", active: mode == TransformMode.border) {
                changeMode(TransformMode.border)
            }
            ChipButton(title: L("Perspektif"), icon: "perspective", active: mode == TransformMode.perspective) {
                changeMode(TransformMode.perspective)
            }
            ChipButton(title: L("Regang"), icon: "arrow.left.and.right", active: mode == TransformMode.stretch) {
                changeMode(TransformMode.stretch)
            }
            ChipButton(title: L("Skala dan putar"), icon: "crop.rotate",
                       active: mode == TransformMode.scaleRotate) {
                changeMode(TransformMode.scaleRotate)
            }
            ChipButton(title: L("Bingkai polos"), icon: "rectangle.inset.filled",
                       active: mode == TransformMode.frame) {
                changeMode(TransformMode.frame)
            }
        }
        .padding(.horizontal, 12)
    }

    private var rotateContent: some View {
        VStack(spacing: 8) {
            SliderRow(title: L("Sudut"), value: angleBinding, range: -180.0...180.0, displayScale: 1)
            HStack(spacing: 8) {
                ChipButton(title: L("90° kiri"), icon: "rotate.left") {
                    quarterTurn(3, label: L("Putar 90°"))
                }
                ChipButton(title: L("90° kanan"), icon: "rotate.right") {
                    quarterTurn(1, label: L("Putar 90°"))
                }
                ChipButton(title: L("180°"), icon: "arrow.triangle.2.circlepath") {
                    quarterTurn(2, label: L("Putar 180°"))
                }
            }
            .padding(.horizontal, 16)
            Toggle(L("Perluas kanvas agar semua terlihat"), isOn: expandBinding)
                .font(.footnote)
                .padding(.horizontal, 16)
            HStack(spacing: 8) {
                ColorRow(title: L("Isi sudut"), color: rotateFillBinding, keepsAlpha: false)
            }
            HStack {
                ChipButton(title: L("Transparan"), active: rotate.fill.a < 0.01) {
                    rotate.fill = RGBAColor.clear
                    refreshPreview()
                }
                Spacer()
            }
            .padding(.horizontal, 16)
        }
    }

    private var resizeContent: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Text(L("Lebar")).font(.footnote)
                TextField("0", text: widthBinding)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)
                    .focused($sizeFocused)
                    .frame(maxWidth: 110)
                Image(systemName: lockAspect ? "lock.fill" : "lock.open")
                    .onTapGesture {
                        lockAspect.toggle()
                    }
                    .accessibilityLabel(Text(L("Kunci proporsi")))
                    .accessibilityAddTraits(AccessibilityTraits.isButton)
                Text(L("Tinggi")).font(.footnote)
                TextField("0", text: heightBinding)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)
                    .focused($sizeFocused)
                    .frame(maxWidth: 110)
                Text("px").font(.footnote).foregroundStyle(Color.secondary)
            }
            .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach([25.0, 50.0, 75.0, 100.0, 150.0, 200.0], id: \.self) { percent in
                        ChipButton(title: String(format: "%.0f%%", percent)) {
                            sizeFocused = false
                            setPercent(percent)
                        }
                    }
                    ChipButton(title: L("Selesai"), icon: "keyboard.chevron.compact.down") {
                        sizeFocused = false
                    }
                }
                .padding(.horizontal, 12)
            }
        }
    }

    private var borderContent: some View {
        VStack(spacing: 6) {
            SliderRow(title: L("Kiri"), value: borderBinding(\.left), range: 0.0...0.5)
            SliderRow(title: L("Atas"), value: borderBinding(\.top), range: 0.0...0.5)
            SliderRow(title: L("Kanan"), value: borderBinding(\.right), range: 0.0...0.5)
            SliderRow(title: L("Bawah"), value: borderBinding(\.bottom), range: 0.0...0.5)
            Toggle(L("Samakan semua sisi"), isOn: $borderLinked)
                .font(.footnote)
                .padding(.horizontal, 16)
            ColorRow(title: L("Warna tepi"), color: borderColorBinding, keepsAlpha: false)
            HStack {
                ChipButton(title: L("Transparan"), active: border.color.a < 0.01) {
                    border.color = RGBAColor.clear
                    refreshPreview()
                }
                Spacer()
            }
            .padding(.horizontal, 16)
        }
    }

    private var perspectiveContent: some View {
        VStack(spacing: 8) {
            SliderRow(title: L("Vertikal"), value: perspectiveBinding(\.vertical), range: -1.0...1.0)
            SliderRow(title: L("Horizontal"), value: perspectiveBinding(\.horizontal), range: -1.0...1.0)
            Toggle(L("Potong sudut kosong otomatis"), isOn: autoCropBinding)
                .font(.footnote)
                .padding(.horizontal, 16)
            Text(L("Berguna untuk meluruskan gedung atau bidang yang tampak miring."))
                .font(.caption)
                .foregroundStyle(Color.secondary)
                .padding(.horizontal, 16)
        }
    }

    private var stretchContent: some View {
        VStack(spacing: 8) {
            FactorSliderRow(title: L("Lebar"), value: placeBinding(\.stretchX), range: 0.25...4.0)
            FactorSliderRow(title: L("Tinggi"), value: placeBinding(\.stretchY), range: 0.25...4.0)
            Text(L("Isi foto diregangkan di dalam bingkai yang sama. Bagian kosong menjadi transparan."))
                .font(.caption)
                .foregroundStyle(Color.secondary)
                .padding(.horizontal, 16)
        }
    }

    private var scaleRotateContent: some View {
        VStack(spacing: 8) {
            FactorSliderRow(title: L("Skala"), value: placeBinding(\.scale), range: 0.25...4.0)
            SliderRow(title: L("Sudut"), value: placeBinding(\.angle), range: -180.0...180.0, displayScale: 1)
            SliderRow(title: L("Kiri-kanan"), value: placeBinding(\.offsetX), range: -0.5...0.5)
            SliderRow(title: L("Atas-bawah"), value: placeBinding(\.offsetY), range: -0.5...0.5)
        }
    }

    private var frameContent: some View {
        VStack(spacing: 8) {
            SliderRow(title: L("Ketebalan"), value: frameBinding(\.thickness), range: 0.0...0.3)
            SliderRow(title: L("Sudut membulat"), value: frameBinding(\.cornerRadius), range: 0.0...0.5)
            ColorRow(title: L("Warna bingkai"), color: frameColorBinding, keepsAlpha: false)
            Text(L("Sudut membulat membuat sudut foto transparan. Simpan sebagai PNG agar tetap transparan."))
                .font(.caption)
                .foregroundStyle(Color.secondary)
                .padding(.horizontal, 16)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch mode {
        case .rotate:
            rotateContent
        case .resize:
            resizeContent
        case .border:
            borderContent
        case .perspective:
            perspectiveContent
        case .stretch:
            stretchContent
        case .scaleRotate:
            scaleRotateContent
        case .frame:
            frameContent
        }
    }

    private var buttonRow: some View {
        HStack {
            Button(L("Batal")) {
                cancel()
            }
            Spacer()
            Button(L("Atur ulang")) {
                rotate = RotateFreeParams()
                border = BorderParams()
                perspective = PerspectiveParams()
                place = ScaleRotateParams()
                frameStyle = FrameParams()
                loadSize()
                refreshPreview()
            }
            Spacer()
            Button(L("Terapkan")) {
                apply()
            }
            .font(.body.weight(.semibold))
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 6)
    }

    var body: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                modePicker
            }
            ScrollView(.vertical, showsIndicators: false) {
                content
                    .padding(.vertical, 4)
            }
            .frame(height: verticalSizeClass == UserInterfaceSizeClass.compact ? 96 : 170)
            buttonRow
        }
        .padding(.top, 10)
        .background(.ultraThinMaterial)
        .onAppear {
            if !loaded {
                loaded = true
                loadSize()
            }
        }
    }
}

/// Baris slider untuk faktor pengali (1,00× = ukuran semula). Geseran dibuat logaritmik supaya
/// memperkecil dan memperbesar terasa seimbang, dan menempel ke 1,00× saat mendekati.
struct FactorSliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>

    private var logValue: Binding<Double> {
        return Binding<Double>(
            get: { return log2(max(value, 0.0001)) },
            set: { v in
                var factor = pow(2.0, v)
                if abs(factor - 1.0) < 0.03 { factor = 1.0 }
                value = factor
            })
    }

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.footnote)
                .frame(minWidth: 72, alignment: .leading)
            Slider(value: logValue, in: log2(range.lowerBound)...log2(range.upperBound))
                .accessibilityLabel(Text(title))
            Text(String(format: "%.2f×", value))
                .font(.footnote.monospacedDigit())
                .foregroundStyle(Color.secondary)
                .frame(minWidth: 52, alignment: .trailing)
        }
        .padding(.horizontal, 16)
    }
}
