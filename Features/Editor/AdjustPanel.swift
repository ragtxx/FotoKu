import SwiftUI

/// Parameter yang bisa diatur lewat slider.
enum AdjustKey: String, CaseIterable, Identifiable {
    case brightness, contrast, exposure, shadows, highlights, saturation, hue
    case temperature, tint, sharpness, blur, vignette, spotlight, matte

    var id: String { return rawValue }

    var title: String {
        switch self {
        case .brightness: return L("Kecerahan")
        case .contrast: return L("Kontras")
        case .exposure: return L("Eksposur")
        case .shadows: return L("Bayangan")
        case .highlights: return L("Sorotan")
        case .saturation: return L("Saturasi")
        case .hue: return L("Hue")
        case .temperature: return L("Suhu")
        case .tint: return L("Tint")
        case .sharpness: return L("Ketajaman")
        case .blur: return L("Blur")
        case .vignette: return L("Vignette")
        case .spotlight: return L("Spotlight")
        case .matte: return L("Matte")
        }
    }

    /// Slider dua arah (-1...1) atau satu arah (0...1).
    var isSigned: Bool {
        switch self {
        case .sharpness, .blur, .vignette, .spotlight, .matte:
            return false
        default:
            return true
        }
    }

    var range: ClosedRange<Double> {
        return isSigned ? (-1.0...1.0) : (0.0...1.0)
    }

    func get(_ p: AdjustParams) -> Double {
        switch self {
        case .brightness: return p.brightness
        case .contrast: return p.contrast
        case .exposure: return p.exposure
        case .shadows: return p.shadows
        case .highlights: return p.highlights
        case .saturation: return p.saturation
        case .hue: return p.hue
        case .temperature: return p.temperature
        case .tint: return p.tint
        case .sharpness: return p.sharpness
        case .blur: return p.blur
        case .vignette: return p.vignette
        case .spotlight: return p.spotlight
        case .matte: return p.matte
        }
    }

    func set(_ p: inout AdjustParams, _ v: Double) {
        switch self {
        case .brightness: p.brightness = v
        case .contrast: p.contrast = v
        case .exposure: p.exposure = v
        case .shadows: p.shadows = v
        case .highlights: p.highlights = v
        case .saturation: p.saturation = v
        case .hue: p.hue = v
        case .temperature: p.temperature = v
        case .tint: p.tint = v
        case .sharpness: p.sharpness = v
        case .blur: p.blur = v
        case .vignette: p.vignette = v
        case .spotlight: p.spotlight = v
        case .matte: p.matte = v
        }
    }
}

/// Panel slider penyesuaian warna. Pratinjau langsung lewat langkah sementara (pending);
/// "Terapkan" menyimpannya sebagai satu tahap riwayat.
struct AdjustPanel: View {
    @ObservedObject var vm: EditorViewModel
    let onClose: () -> Void

    @State private var params = AdjustParams()
    @State private var selected: AdjustKey = .brightness

    private var sliderBinding: Binding<Double> {
        return Binding<Double>(
            get: { return selected.get(params) },
            set: { newValue in
                var p = params
                selected.set(&p, newValue)
                params = p
                vm.setPending(EditStep.adjusting(p))
            })
    }

    private func chip(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        return Button(action: action) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(active ? Color.accentColor : Color.gray.opacity(0.25))
                .foregroundStyle(active ? Color.white : Color.primary)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        VStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(AdjustKey.allCases) { key in
                        chip(key.title, active: selected == key) { selected = key }
                    }
                    chip(L("Inversi"), active: params.invert) {
                        params.invert.toggle()
                        vm.setPending(EditStep.adjusting(params))
                    }
                    chip(L("Abu-abu"), active: params.grayscale) {
                        params.grayscale.toggle()
                        vm.setPending(EditStep.adjusting(params))
                    }
                }
                .padding(.horizontal, 12)
            }

            HStack {
                Text(selected.title).font(.subheadline.weight(.semibold))
                Spacer()
                Text(String(format: "%.0f", selected.get(params) * 100))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(Color.secondary)
            }
            .padding(.horizontal, 16)

            Slider(value: sliderBinding, in: selected.range)
                .padding(.horizontal, 16)

            HStack {
                Button(L("Batal")) {
                    vm.setPending(nil)
                    onClose()
                }
                Spacer()
                Button(L("Atur ulang")) {
                    params = AdjustParams()
                    vm.setPending(nil)
                }
                Spacer()
                Button(L("Terapkan")) {
                    if !params.isIdentity {
                        vm.commit(EditStep.adjusting(params), label: L("Warna"))
                    } else {
                        vm.setPending(nil)
                    }
                    onClose()
                }
                .font(.body.weight(.semibold))
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 6)
        }
        .padding(.top, 10)
        .background(.ultraThinMaterial)
    }
}
