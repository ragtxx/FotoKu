import SwiftUI

enum ColorToolMode {
    case curves
    case rgb
    case tone
}

/// Saluran yang sedang diedit pada editor kurva.
enum CurveChannel: CaseIterable, Identifiable {
    case master
    case red
    case green
    case blue

    var id: Int {
        switch self {
        case .master: return 0
        case .red: return 1
        case .green: return 2
        case .blue: return 3
        }
    }

    var title: String {
        switch self {
        case .master: return L("Semua")
        case .red: return L("Merah")
        case .green: return L("Hijau")
        case .blue: return L("Biru")
        }
    }

    var lineColor: Color {
        switch self {
        case .master: return Color.primary
        case .red: return Color.red
        case .green: return Color.green
        case .blue: return Color.blue
        }
    }

    func points(in p: CurvesParams) -> [CurvePoint] {
        switch self {
        case .master: return p.master
        case .red: return p.red
        case .green: return p.green
        case .blue: return p.blue
        }
    }

    func set(_ points: [CurvePoint], in p: inout CurvesParams) {
        switch self {
        case .master: p.master = points
        case .red: p.red = points
        case .green: p.green = points
        case .blue: p.blue = points
        }
    }
}

/// Bentuk kurva siap pakai, alternatif menyeret titik (juga membantu pengguna VoiceOver).
enum CurvePreset: CaseIterable, Identifiable {
    case straight
    case contrast
    case brighter
    case darker
    case faded

    var id: Int {
        switch self {
        case .straight: return 0
        case .contrast: return 1
        case .brighter: return 2
        case .darker: return 3
        case .faded: return 4
        }
    }

    var title: String {
        switch self {
        case .straight: return L("Lurus")
        case .contrast: return L("Kontras")
        case .brighter: return L("Terang")
        case .darker: return L("Gelap")
        case .faded: return L("Pudar")
        }
    }

    /// Lima titik pada x = 0, 0,25, 0,5, 0,75, 1.
    var points: [CurvePoint] {
        let ys: [Double]
        switch self {
        case .straight: ys = [0, 0.25, 0.5, 0.75, 1]
        case .contrast: ys = [0, 0.19, 0.5, 0.82, 1]
        case .brighter: ys = [0, 0.33, 0.62, 0.86, 1]
        case .darker: ys = [0, 0.18, 0.4, 0.65, 1]
        case .faded: ys = [0.08, 0.28, 0.52, 0.76, 0.94]
        }
        let xs: [Double] = [0, 0.25, 0.5, 0.75, 1]
        var out: [CurvePoint] = []
        for i in 0..<xs.count {
            out.append(CurvePoint(x: xs[i], y: ys[i]))
        }
        return out
    }
}

/// Grafik kurva nada. Titik kontrol diseret dengan jari; titik ujung hanya naik-turun.
struct CurveEditorView: View {
    @Binding var points: [CurvePoint]
    let lineColor: Color
    let onChange: () -> Void

    @State private var dragIndex: Int? = nil

    private let hitRadius: CGFloat = 30

    private func gridPath(_ size: CGSize) -> Path {
        var path = Path()
        for i in 1..<4 {
            let f = CGFloat(i) / 4.0
            path.move(to: CGPoint(x: f * size.width, y: 0))
            path.addLine(to: CGPoint(x: f * size.width, y: size.height))
            path.move(to: CGPoint(x: 0, y: f * size.height))
            path.addLine(to: CGPoint(x: size.width, y: f * size.height))
        }
        return path
    }

    private func diagonalPath(_ size: CGSize) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: size.height))
        path.addLine(to: CGPoint(x: size.width, y: 0))
        return path
    }

    private func curvePath(_ size: CGSize) -> Path {
        let table = ColorPipeline.curveTable(points, count: 65)
        var path = Path()
        for (i, y) in table.enumerated() {
            let x = Double(i) / Double(table.count - 1)
            let pt = CurveEditorMath.screenPoint(CurvePoint(x: x, y: y), size: size)
            if i == 0 {
                path.move(to: pt)
            } else {
                path.addLine(to: pt)
            }
        }
        return path
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Rectangle().fill(Color.gray.opacity(0.15))
                gridPath(geo.size).stroke(Color.gray.opacity(0.35), lineWidth: 0.5)
                diagonalPath(geo.size).stroke(Color.gray.opacity(0.5),
                                              style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                curvePath(geo.size).stroke(lineColor, lineWidth: 2)
                ForEach(0..<points.count, id: \.self) { i in
                    Circle()
                        .fill(dragIndex == i ? lineColor : Color.white)
                        .overlay(Circle().stroke(lineColor, lineWidth: 2))
                        .frame(width: 16, height: 16)
                        .position(CurveEditorMath.screenPoint(points[i], size: geo.size))
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if dragIndex == nil {
                            dragIndex = CurveEditorMath.nearestIndex(points, to: value.startLocation,
                                                                     size: geo.size, radius: hitRadius)
                        }
                        guard let i = dragIndex else { return }
                        points = CurveEditorMath.moved(points, index: i, to: value.location, size: geo.size)
                        onChange()
                    }
                    .onEnded { _ in
                        dragIndex = nil
                    }
            )
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(L("Grafik kurva nada")))
        .accessibilityHint(Text(L("Pakai tombol bentuk kurva di bawahnya untuk mengubah kurva.")))
    }
}

/// Panel "Kurva": kurva nada, penyesuaian RGB, dan warna sorotan/midtone. Pratinjau langsung lewat
/// langkah sementara; "Terapkan" menyimpan tab yang sedang terbuka sebagai satu tahap riwayat.
struct ColorToolsPanel: View {
    @ObservedObject var vm: EditorViewModel
    let onClose: () -> Void

    @State private var mode: ColorToolMode = ColorToolMode.curves
    @State private var curves = CurvesParams()
    @State private var channel: CurveChannel = CurveChannel.master
    @State private var rgb = RGBAdjustParams()
    @State private var tone = ToneColorParams()
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    // MARK: Pratinjau dan aksi

    private func refreshPreview() {
        switch mode {
        case .curves:
            vm.setPending(curves.isIdentity ? nil : EditStep.applyingCurves(curves))
        case .rgb:
            vm.setPending(rgb.isIdentity ? nil : EditStep.adjustingRGB(rgb))
        case .tone:
            vm.setPending(tone.isIdentity ? nil : EditStep.toning(tone))
        }
    }

    private func changeMode(_ newMode: ColorToolMode) {
        if mode == newMode { return }
        mode = newMode
        refreshPreview()
    }

    private func cancel() {
        vm.setPending(nil)
        onClose()
    }

    private func resetAll() {
        curves = CurvesParams()
        rgb = RGBAdjustParams()
        tone = ToneColorParams()
        vm.setPending(nil)
    }

    private func apply() {
        switch mode {
        case .curves:
            if curves.isIdentity {
                vm.setPending(nil)
            } else {
                vm.commit(EditStep.applyingCurves(curves), label: L("Kurva"))
            }
        case .rgb:
            if rgb.isIdentity {
                vm.setPending(nil)
            } else {
                vm.commit(EditStep.adjustingRGB(rgb), label: L("RGB"))
            }
        case .tone:
            if tone.isIdentity {
                vm.setPending(nil)
            } else {
                vm.commit(EditStep.toning(tone), label: L("Nada warna"))
            }
        }
        onClose()
    }

    // MARK: Bindings

    private var pointsBinding: Binding<[CurvePoint]> {
        return Binding<[CurvePoint]>(
            get: { return channel.points(in: curves) },
            set: { newPoints in
                var p = curves
                channel.set(newPoints, in: &p)
                curves = p
            })
    }

    private func rgbBinding(_ keyPath: WritableKeyPath<RGBAdjustParams, Double>) -> Binding<Double> {
        return Binding<Double>(
            get: { return rgb[keyPath: keyPath] },
            set: { v in
                rgb[keyPath: keyPath] = v
                refreshPreview()
            })
    }

    private func toneValue(_ keyPath: WritableKeyPath<ToneColorParams, Double>) -> Binding<Double> {
        return Binding<Double>(
            get: { return tone[keyPath: keyPath] },
            set: { v in
                tone[keyPath: keyPath] = v
                refreshPreview()
            })
    }

    private func toneColor(_ keyPath: WritableKeyPath<ToneColorParams, RGBAColor>) -> Binding<RGBAColor> {
        return Binding<RGBAColor>(
            get: { return tone[keyPath: keyPath] },
            set: { v in
                tone[keyPath: keyPath] = v
                refreshPreview()
            })
    }

    // MARK: Tampilan

    private var modePicker: some View {
        HStack(spacing: 8) {
            ChipButton(title: L("Kurva"), icon: "chart.line.uptrend.xyaxis", active: mode == ColorToolMode.curves) {
                changeMode(ColorToolMode.curves)
            }
            ChipButton(title: L("RGB"), icon: "slider.horizontal.3", active: mode == ColorToolMode.rgb) {
                changeMode(ColorToolMode.rgb)
            }
            ChipButton(title: L("Nada warna"), icon: "paintpalette", active: mode == ColorToolMode.tone) {
                changeMode(ColorToolMode.tone)
            }
        }
        .padding(.horizontal, 12)
    }

    private var editorSize: CGFloat {
        return verticalSizeClass == UserInterfaceSizeClass.compact ? 92 : 150
    }

    private var curvesContent: some View {
        VStack(spacing: 8) {
            HStack(alignment: .top, spacing: 14) {
                CurveEditorView(points: pointsBinding, lineColor: channel.lineColor) {
                    refreshPreview()
                }
                .frame(width: editorSize, height: editorSize)
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(CurveChannel.allCases) { item in
                        ChipButton(title: item.title, active: channel == item) {
                            channel = item
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(CurvePreset.allCases) { preset in
                        ChipButton(title: preset.title) {
                            channel.set(preset.points, in: &curves)
                            refreshPreview()
                        }
                    }
                }
                .padding(.horizontal, 12)
            }
        }
    }

    private var rgbContent: some View {
        VStack(spacing: 8) {
            SliderRow(title: L("Merah"), value: rgbBinding(\.red), range: -1.0...1.0)
            SliderRow(title: L("Hijau"), value: rgbBinding(\.green), range: -1.0...1.0)
            SliderRow(title: L("Biru"), value: rgbBinding(\.blue), range: -1.0...1.0)
        }
    }

    private var toneContent: some View {
        VStack(spacing: 8) {
            ColorRow(title: L("Warna sorotan"), color: toneColor(\.highlightColor), keepsAlpha: false)
            SliderRow(title: L("Jumlah sorotan"), value: toneValue(\.highlightAmount), range: 0.0...1.0)
            ColorRow(title: L("Warna midtone"), color: toneColor(\.midtoneColor), keepsAlpha: false)
            SliderRow(title: L("Jumlah midtone"), value: toneValue(\.midtoneAmount), range: 0.0...1.0)
            Text(L("Sorotan = bagian terang foto. Midtone = bagian yang tidak terlalu terang dan tidak terlalu gelap."))
                .font(.caption)
                .foregroundStyle(Color.secondary)
                .padding(.horizontal, 16)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch mode {
        case .curves:
            curvesContent
        case .rgb:
            ScrollView(.vertical, showsIndicators: false) {
                rgbContent.padding(.vertical, 4)
            }
            .frame(height: verticalSizeClass == UserInterfaceSizeClass.compact ? 96 : 150)
        case .tone:
            ScrollView(.vertical, showsIndicators: false) {
                toneContent.padding(.vertical, 4)
            }
            .frame(height: verticalSizeClass == UserInterfaceSizeClass.compact ? 96 : 190)
        }
    }

    private var buttonRow: some View {
        HStack {
            Button(L("Batal")) {
                cancel()
            }
            Spacer()
            Button(L("Atur ulang")) {
                resetAll()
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
            content
            buttonRow
        }
        .padding(.top, 10)
        .background(.ultraThinMaterial)
    }
}
