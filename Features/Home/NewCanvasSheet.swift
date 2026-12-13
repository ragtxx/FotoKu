import SwiftUI

/// Lembar untuk membuat kanvas kosong: pilih ukuran dan warna latar.
struct NewCanvasSheet: View {
    let onCreate: (Int, Int, RGBAColor) -> Void
    @Environment(\.dismiss) private var dismiss

    private struct Preset: Identifiable {
        let id: Int
        let title: String
        let width: Int
        let height: Int
    }

    private let presets: [Preset] = [
        Preset(id: 0, title: "Persegi", width: 2048, height: 2048),
        Preset(id: 1, title: "Potret 4:5", width: 1600, height: 2000),
        Preset(id: 2, title: "Lanskap 16:9", width: 2400, height: 1350),
        Preset(id: 3, title: "Cerita 9:16", width: 1350, height: 2400),
        Preset(id: 4, title: "Foto 4:3", width: 2400, height: 1800)
    ]

    @State private var selected = 0
    @State private var background = Color.white
    @State private var customW = "2000"
    @State private var customH = "2000"
    @State private var useCustom = false

    private func sizeValues() -> (Int, Int) {
        if useCustom {
            let w = Int(customW) ?? 2000
            let h = Int(customH) ?? 2000
            return (min(max(w, 64), 4096), min(max(h, 64), 4096))
        }
        let p = presets[min(max(selected, 0), presets.count - 1)]
        return (p.width, p.height)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(L("Ukuran")) {
                    ForEach(presets) { preset in
                        Button {
                            selected = preset.id
                            useCustom = false
                        } label: {
                            HStack {
                                Text(L(preset.title))
                                Spacer()
                                Text("\(preset.width) × \(preset.height)")
                                    .foregroundStyle(Color.secondary)
                                if !useCustom && selected == preset.id {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                        .foregroundStyle(Color.primary)
                    }
                    Toggle(L("Ukuran sendiri"), isOn: $useCustom)
                    if useCustom {
                        HStack {
                            TextField(L("Lebar"), text: $customW)
                                .keyboardType(.numberPad)
                            Text("×")
                            TextField(L("Tinggi"), text: $customH)
                                .keyboardType(.numberPad)
                        }
                    }
                }
                Section(L("Warna latar")) {
                    ColorPicker(L("Warna"), selection: $background, supportsOpacity: false)
                }
            }
            .navigationTitle(L("Kanvas kosong"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(L("Batal")) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L("Buat")) {
                        let size = sizeValues()
                        onCreate(size.0, size.1, RGBAColor(swiftUI: background))
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
