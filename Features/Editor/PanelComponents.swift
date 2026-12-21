import SwiftUI

/// Tombol berbentuk kapsul yang dipakai di semua panel.
struct ChipButton: View {
    let title: String
    var icon: String? = nil
    var active: Bool = false
    var destructive: Bool = false
    let action: () -> Void

    private var foreground: Color {
        if active { return Color.white }
        if destructive { return Color.red }
        return Color.primary
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let name = icon {
                    Image(systemName: name)
                }
                Text(title)
                    .lineLimit(1)
            }
            .font(.footnote.weight(.semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(active ? Color.accentColor : Color.gray.opacity(0.25))
            .foregroundStyle(foreground)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(active ? AccessibilityTraits.isSelected : AccessibilityTraits())
    }
}

/// Baris slider dengan judul dan angka.
struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var displayScale: Double = 100
    var onEditingChanged: (Bool) -> Void = { _ in }

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.footnote)
                .frame(minWidth: 72, alignment: .leading)
            Slider(value: $value, in: range, onEditingChanged: onEditingChanged)
                .accessibilityLabel(Text(title))
            Text(String(format: "%.0f", value * displayScale))
                .font(.footnote.monospacedDigit())
                .foregroundStyle(Color.secondary)
                .frame(minWidth: 40, alignment: .trailing)
        }
        .padding(.horizontal, 16)
    }
}

/// Baris pilihan warna: deretan warna siap pakai ditambah pemilih warna bebas.
struct ColorRow: View {
    let title: String
    @Binding var color: RGBAColor
    /// true: warna baru memakai transparansi warna lama (mis. bayangan). false: selalu tidak transparan.
    var keepsAlpha: Bool = true

    static let palette: [RGBAColor] = [
        RGBAColor.white, RGBAColor.black, RGBAColor.red, RGBAColor.orange, RGBAColor.yellow,
        RGBAColor.green, RGBAColor.blue, RGBAColor.purple, RGBAColor.pink,
        RGBAColor(r: 0.5, g: 0.5, b: 0.5)
    ]

    private var targetAlpha: Double {
        return keepsAlpha ? color.a : 1.0
    }

    private var pickerBinding: Binding<Color> {
        return Binding<Color>(
            get: { return color.swiftUIColor },
            set: { newColor in
                let picked = RGBAColor(swiftUI: newColor)
                color = picked.withAlpha(targetAlpha)
            })
    }

    private func isSame(_ a: RGBAColor, _ b: RGBAColor) -> Bool {
        return abs(a.r - b.r) < 0.01 && abs(a.g - b.g) < 0.01 && abs(a.b - b.b) < 0.01
    }

    private func swatch(_ c: RGBAColor) -> some View {
        let selected = isSame(c, color) && color.a > 0.01
        return Button {
            color = c.withAlpha(targetAlpha)
        } label: {
            Circle()
                .fill(c.swiftUIColor)
                .frame(width: 28, height: 28)
                .overlay(Circle().stroke(Color.gray.opacity(0.6), lineWidth: 1))
                .overlay(Circle().stroke(Color.accentColor, lineWidth: selected ? 3 : 0).padding(-3))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(selected ? AccessibilityTraits.isSelected : AccessibilityTraits())
    }

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.footnote)
                .frame(minWidth: 72, alignment: .leading)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(0..<ColorRow.palette.count, id: \.self) { index in
                        swatch(ColorRow.palette[index])
                    }
                }
                .padding(.vertical, 5)
                .padding(.horizontal, 4)
            }
            ColorPicker(title, selection: pickerBinding, supportsOpacity: false)
                .labelsHidden()
        }
        .padding(.horizontal, 16)
    }
}
