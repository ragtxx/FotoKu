import SwiftUI

/// Tab pada editor objek.
enum ObjectEditorTab: String, Identifiable {
    case content
    case font
    case color
    case outline
    case shadow
    case bubble
    case photo
    case position

    var id: String { return rawValue }

    var title: String {
        switch self {
        case .content: return L("Teks")
        case .font: return L("Font")
        case .color: return L("Warna")
        case .outline: return L("Garis")
        case .shadow: return L("Bayangan teks")
        case .bubble: return L("Balon")
        case .photo: return L("Foto")
        case .position: return L("Posisi")
        }
    }
}

/// Kapan perubahan objek dicatat ke riwayat.
enum CommitMode {
    case now        // langsung (tombol pilihan)
    case soon       // setelah jeda singkat (pemilih warna)
    case manual     // dicatat oleh pemanggil (slider, kolom teks)
}

/// Editor untuk objek yang sedang dipilih: teks, balon, stiker, atau foto sisipan.
struct ObjectEditorView: View {
    @ObservedObject var vm: EditorViewModel
    let id: UUID
    let object: CanvasObject
    @Binding var selectedID: UUID?
    let onClose: () -> Void

    @State private var tab: ObjectEditorTab = ObjectEditorTab.content
    @FocusState private var focused: Bool
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    // MARK: Akses data

    private var tabs: [ObjectEditorTab] {
        switch object.type {
        case .text:
            return [ObjectEditorTab.content, ObjectEditorTab.font, ObjectEditorTab.color,
                    ObjectEditorTab.outline, ObjectEditorTab.shadow, ObjectEditorTab.position]
        case .bubble:
            return [ObjectEditorTab.bubble, ObjectEditorTab.content, ObjectEditorTab.font,
                    ObjectEditorTab.color, ObjectEditorTab.position]
        case .sticker:
            return [ObjectEditorTab.position]
        case .image:
            return [ObjectEditorTab.photo, ObjectEditorTab.position]
        }
    }

    private var effectiveTab: ObjectEditorTab {
        if tabs.contains(tab) { return tab }
        return tabs[0]
    }

    private func textOf(_ o: CanvasObject) -> TextSpec? {
        if o.type == ObjectType.bubble {
            return o.bubble?.text
        }
        return o.text
    }

    private var currentText: TextSpec? {
        guard let o = vm.object(withID: id) else { return nil }
        return textOf(o)
    }

    private func editText(_ change: (inout TextSpec) -> Void) {
        vm.updateObject(id: id) { o in
            if o.type == ObjectType.bubble {
                if var b = o.bubble {
                    change(&b.text)
                    o.bubble = b
                }
            } else {
                if var t = o.text {
                    change(&t)
                    o.text = t
                }
            }
        }
    }

    private func editBubble(_ change: (inout BubbleSpec) -> Void) {
        vm.updateObject(id: id) { o in
            if var b = o.bubble {
                change(&b)
                o.bubble = b
            }
        }
    }

    private func finish(_ mode: CommitMode, _ label: String) {
        switch mode {
        case .now:
            vm.commitPendingObjects(label: label)
        case .soon:
            vm.commitPendingObjectsSoon(label: label)
        case .manual:
            break
        }
    }

    private func textBinding<T>(_ keyPath: WritableKeyPath<TextSpec, T>, _ fallback: T,
                                _ mode: CommitMode = CommitMode.now) -> Binding<T> {
        return Binding<T>(
            get: {
                if let t = currentText {
                    return t[keyPath: keyPath]
                }
                return fallback
            },
            set: { newValue in
                editText { spec in
                    spec[keyPath: keyPath] = newValue
                }
                finish(mode, L("Ubah teks"))
            })
    }

    private func bubbleBinding<T>(_ keyPath: WritableKeyPath<BubbleSpec, T>, _ fallback: T,
                                  _ mode: CommitMode = CommitMode.now) -> Binding<T> {
        return Binding<T>(
            get: {
                if let b = vm.object(withID: id)?.bubble {
                    return b[keyPath: keyPath]
                }
                return fallback
            },
            set: { newValue in
                editBubble { spec in
                    spec[keyPath: keyPath] = newValue
                }
                finish(mode, L("Ubah balon"))
            })
    }

    private func objectBinding<T>(_ keyPath: WritableKeyPath<CanvasObject, T>, _ fallback: T,
                                  _ mode: CommitMode = CommitMode.now) -> Binding<T> {
        return Binding<T>(
            get: {
                if let o = vm.object(withID: id) {
                    return o[keyPath: keyPath]
                }
                return fallback
            },
            set: { newValue in
                vm.updateObject(id: id) { o in
                    o[keyPath: keyPath] = newValue
                }
                finish(mode, L("Ubah objek"))
            })
    }

    private func sliderEnded(_ editing: Bool) {
        if !editing {
            vm.commitPendingObjects(label: L("Ubah objek"))
        }
    }

    // MARK: Bilah aksi

    private func duplicate() {
        if let newID = vm.duplicateObject(id: id) {
            selectedID = newID
        }
    }

    private var actionBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ChipButton(title: L("Gandakan"), icon: "doc.on.doc") {
                    duplicate()
                }
                ChipButton(title: L("Ke depan"), icon: "arrow.up.to.line") {
                    vm.moveObjectToFront(id: id)
                }
                ChipButton(title: L("Ke belakang"), icon: "arrow.down.to.line") {
                    vm.moveObjectToBack(id: id)
                }
                ChipButton(title: L("Terapkan ke gambar"), icon: "checkmark.circle") {
                    vm.applyLiveToImage()
                    selectedID = nil
                }
                ChipButton(title: L("Hapus"), icon: "trash", destructive: true) {
                    vm.deleteObject(id: id)
                    selectedID = nil
                }
            }
            .padding(.horizontal, 12)
        }
    }

    private var tabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(tabs) { item in
                    ChipButton(title: item.title, active: effectiveTab == item) {
                        tab = item
                    }
                }
            }
            .padding(.horizontal, 12)
        }
    }

    // MARK: Isi tab

    private func alignmentChip(_ value: Int, title: String, icon: String) -> some View {
        let active = (currentText?.alignment ?? 1) == value
        return ChipButton(title: title, icon: icon, active: active) {
            editText { spec in
                spec.alignment = value
            }
            vm.commitPendingObjects(label: L("Ubah teks"))
        }
    }

    private var contentTab: some View {
        VStack(spacing: 8) {
            TextField(L("Ketik teks"), text: textBinding(\.string, "", CommitMode.manual), axis: .vertical)
                .lineLimit(1...3)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .padding(.horizontal, 16)
            HStack(spacing: 8) {
                alignmentChip(0, title: L("Kiri"), icon: "text.alignleft")
                alignmentChip(1, title: L("Tengah"), icon: "text.aligncenter")
                alignmentChip(2, title: L("Kanan"), icon: "text.alignright")
            }
            .padding(.horizontal, 16)
        }
        .onChange(of: focused) { isFocused in
            if !isFocused {
                vm.commitPendingObjects(label: L("Ubah teks"))
            }
        }
    }

    private func designTitle(_ design: Int) -> String {
        switch design {
        case 1: return L("Serif")
        case 2: return L("Bulat")
        case 3: return L("Monospasi")
        default: return L("Standar")
        }
    }

    private var fontTab: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(0..<4, id: \.self) { design in
                        ChipButton(title: designTitle(design), active: (currentText?.design ?? 0) == design) {
                            editText { spec in
                                spec.design = design
                            }
                            vm.commitPendingObjects(label: L("Ubah teks"))
                        }
                    }
                    ChipButton(title: L("Tebal"), icon: "bold", active: currentText?.bold ?? false) {
                        let value = !(currentText?.bold ?? false)
                        editText { spec in
                            spec.bold = value
                        }
                        vm.commitPendingObjects(label: L("Ubah teks"))
                    }
                    ChipButton(title: L("Miring"), icon: "italic", active: currentText?.italic ?? false) {
                        let value = !(currentText?.italic ?? false)
                        editText { spec in
                            spec.italic = value
                        }
                        vm.commitPendingObjects(label: L("Ubah teks"))
                    }
                }
                .padding(.horizontal, 12)
            }
            SliderRow(title: L("Ukuran"), value: textBinding(\.fontSize, 0.09, CommitMode.manual),
                      range: 0.02...0.4, onEditingChanged: sliderEnded)
            SliderRow(title: L("Jarak baris"), value: textBinding(\.lineSpacing, 0.0, CommitMode.manual),
                      range: 0.0...1.0, onEditingChanged: sliderEnded)
        }
    }

    private var colorTab: some View {
        VStack(spacing: 8) {
            if object.type == ObjectType.bubble {
                ColorRow(title: L("Warna balon"), color: bubbleBinding(\.fill, RGBAColor.white, CommitMode.soon),
                         keepsAlpha: false)
                ColorRow(title: L("Garis balon"), color: bubbleBinding(\.border, RGBAColor.black, CommitMode.soon),
                         keepsAlpha: false)
                ColorRow(title: L("Warna teks"), color: textBinding(\.fill, RGBAColor.black, CommitMode.soon),
                         keepsAlpha: false)
                SliderRow(title: L("Tebal garis"), value: bubbleBinding(\.borderWidth, 0.006, CommitMode.manual),
                          range: 0.0...0.03, displayScale: 1000, onEditingChanged: sliderEnded)
            } else {
                ColorRow(title: L("Warna isi"), color: textBinding(\.fill, RGBAColor.white, CommitMode.soon),
                         keepsAlpha: false)
                SliderRow(title: L("Transparansi"), value: objectBinding(\.opacity, 1.0, CommitMode.manual),
                          range: 0.1...1.0, onEditingChanged: sliderEnded)
            }
        }
    }

    private var outlineTab: some View {
        VStack(spacing: 8) {
            Toggle(L("Garis tepi"), isOn: textBinding(\.strokeOn, true))
                .padding(.horizontal, 16)
            SliderRow(title: L("Tebal garis"), value: textBinding(\.strokeWidth, 0.1, CommitMode.manual),
                      range: 0.0...0.4, onEditingChanged: sliderEnded)
            ColorRow(title: L("Warna garis"), color: textBinding(\.strokeColor, RGBAColor.black, CommitMode.soon),
                     keepsAlpha: false)
        }
    }

    private var shadowTab: some View {
        VStack(spacing: 8) {
            Toggle(L("Bayangan teks"), isOn: textBinding(\.shadowOn, false))
                .padding(.horizontal, 16)
            ColorRow(title: L("Warna bayangan"),
                     color: textBinding(\.shadowColor, RGBAColor(r: 0, g: 0, b: 0, a: 0.6), CommitMode.soon))
            SliderRow(title: L("Bayangan X"), value: textBinding(\.shadowX, 0.04, CommitMode.manual),
                      range: -0.3...0.3, onEditingChanged: sliderEnded)
            SliderRow(title: L("Bayangan Y"), value: textBinding(\.shadowY, 0.06, CommitMode.manual),
                      range: -0.3...0.3, onEditingChanged: sliderEnded)
            SliderRow(title: L("Keburaman"), value: textBinding(\.shadowBlur, 0.08, CommitMode.manual),
                      range: 0.0...0.4, onEditingChanged: sliderEnded)
        }
    }

    private func styleTitle(_ style: BubbleStyle) -> String {
        switch style {
        case .speech: return L("Bicara")
        case .thought: return L("Pikiran")
        case .scream: return L("Teriak")
        case .whisper: return L("Bisik")
        }
    }

    private var bubbleTab: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(BubbleStyle.allCases, id: \.self) { style in
                        ChipButton(title: styleTitle(style),
                                   active: vm.object(withID: id)?.bubble?.style == style) {
                            editBubble { spec in
                                spec.style = style
                            }
                            vm.commitPendingObjects(label: L("Ubah balon"))
                        }
                    }
                }
                .padding(.horizontal, 12)
            }
            HStack(spacing: 8) {
                ChipButton(title: L("Bulat"), active: vm.object(withID: id)?.bubble?.shape == BubbleShape.round) {
                    editBubble { spec in
                        spec.shape = BubbleShape.round
                    }
                    vm.commitPendingObjects(label: L("Ubah balon"))
                }
                ChipButton(title: L("Persegi"), active: vm.object(withID: id)?.bubble?.shape == BubbleShape.square) {
                    editBubble { spec in
                        spec.shape = BubbleShape.square
                    }
                    vm.commitPendingObjects(label: L("Ubah balon"))
                }
            }
            .padding(.horizontal, 16)
            Text(L("Seret titik kuning di kanvas untuk mengarahkan ekor balon."))
                .font(.footnote)
                .foregroundStyle(Color.secondary)
                .padding(.horizontal, 16)
        }
    }

    private func blendTitle(_ blend: ImageBlend) -> String {
        switch blend {
        case .normal: return L("Normal")
        case .multiply: return L("Kalikan")
        case .add: return L("Tambah")
        case .replace: return L("Ganti")
        }
    }

    private func blendHint(_ blend: ImageBlend) -> String {
        switch blend {
        case .normal:
            return L("Foto sisipan menutupi gambar di bawahnya.")
        case .multiply:
            return L("Warna dikalikan dengan gambar di bawahnya, hasilnya lebih gelap. Cocok untuk bayangan dan tekstur.")
        case .add:
            return L("Warna dijumlahkan dengan gambar di bawahnya, hasilnya lebih terang. Cocok untuk cahaya dan api.")
        case .replace:
            return L("Foto sisipan menimpa piksel di bawahnya, termasuk bagian yang transparan (jadi berlubang).")
        }
    }

    private func setBlend(_ blend: ImageBlend) {
        vm.updateObject(id: id) { o in
            if var spec = o.image {
                spec.blend = blend
                o.image = spec
            }
        }
        vm.commitPendingObjects(label: L("Ubah mode campur"))
    }

    private var photoTab: some View {
        let current = vm.object(withID: id)?.image?.blend ?? ImageBlend.normal
        return VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(ImageBlend.allCases, id: \.self) { blend in
                        ChipButton(title: blendTitle(blend), active: current == blend) {
                            setBlend(blend)
                        }
                    }
                }
                .padding(.horizontal, 12)
            }
            Text(blendHint(current))
                .font(.footnote)
                .foregroundStyle(Color.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
            if current != ImageBlend.normal {
                Text(L("Pratinjau di layar bisa sedikit berbeda; hasil akhir dihitung saat Terapkan atau ekspor."))
                    .font(.caption)
                    .foregroundStyle(Color.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
            }
        }
    }

    private var rotationDegrees: Binding<Double> {
        return Binding<Double>(
            get: {
                let radians = vm.object(withID: id)?.rotation ?? 0.0
                var degrees = (radians * 180.0 / Double.pi).truncatingRemainder(dividingBy: 360.0)
                if degrees > 180.0 { degrees -= 360.0 }
                if degrees < -180.0 { degrees += 360.0 }
                return degrees
            },
            set: { degrees in
                vm.updateObject(id: id) { o in
                    o.rotation = degrees * Double.pi / 180.0
                }
            })
    }

    private var positionTab: some View {
        VStack(spacing: 8) {
            SliderRow(title: L("Ukuran"), value: objectBinding(\.scale, 1.0, CommitMode.manual),
                      range: 0.1...4.0, onEditingChanged: sliderEnded)
            SliderRow(title: L("Putar"), value: rotationDegrees,
                      range: -180.0...180.0, displayScale: 1, onEditingChanged: sliderEnded)
            SliderRow(title: L("Transparansi"), value: objectBinding(\.opacity, 1.0, CommitMode.manual),
                      range: 0.1...1.0, onEditingChanged: sliderEnded)
            if object.type == ObjectType.sticker || object.type == ObjectType.image {
                HStack {
                    ChipButton(title: L("Cermin"), icon: "arrow.left.and.right.righttriangle.left.righttriangle.right",
                               active: vm.object(withID: id)?.flipX ?? false) {
                        let value = !(vm.object(withID: id)?.flipX ?? false)
                        vm.updateObject(id: id) { o in
                            o.flipX = value
                        }
                        vm.commitPendingObjects(label: L("Cermin objek"))
                    }
                    Spacer()
                }
                .padding(.horizontal, 16)
            } else {
                SliderRow(title: L("Lebar teks"), value: textBinding(\.maxWidth, 0.85, CommitMode.manual),
                          range: 0.2...1.0, onEditingChanged: sliderEnded)
            }
        }
    }

    @ViewBuilder
    private var tabContent: some View {
        switch effectiveTab {
        case .content:
            contentTab
        case .font:
            fontTab
        case .color:
            colorTab
        case .outline:
            outlineTab
        case .shadow:
            shadowTab
        case .bubble:
            bubbleTab
        case .photo:
            photoTab
        case .position:
            positionTab
        }
    }

    private var doneRow: some View {
        HStack {
            Spacer()
            Button(L("Selesai")) {
                focused = false
                vm.flushPendingObjects()
                selectedID = nil
                onClose()
            }
            .font(.body.weight(.semibold))
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 6)
    }

    var body: some View {
        VStack(spacing: 6) {
            actionBar
            if tabs.count > 1 {
                tabBar
            }
            ScrollView(.vertical, showsIndicators: false) {
                tabContent
                    .padding(.vertical, 4)
            }
            .frame(height: verticalSizeClass == UserInterfaceSizeClass.compact ? 84 : 126)
            doneRow
        }
    }
}
