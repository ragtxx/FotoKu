import SwiftUI
import PhotosUI

enum ObjectToolKind {
    case text
    case bubble
    case sticker
    case photo
}

/// Panel bawah untuk alat Teks, Balon, Stiker, dan Sisipkan (foto kedua). Bila ada objek terpilih, panel menampilkan
/// editornya; bila tidak, panel menampilkan pilihan untuk menambah objek baru.
struct ObjectsPanel: View {
    @ObservedObject var vm: EditorViewModel
    let kind: ObjectToolKind
    @Binding var selectedID: UUID?
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            if let id = selectedID, let object = vm.object(withID: id) {
                ObjectEditorView(vm: vm, id: id, object: object, selectedID: $selectedID, onClose: onClose)
            } else {
                ObjectAddView(vm: vm, kind: kind, selectedID: $selectedID, onClose: onClose)
            }
        }
        .padding(.top, 8)
        .background(.ultraThinMaterial)
        .onDisappear {
            vm.flushPendingObjects()
        }
    }
}

/// Pilihan untuk menambah teks, balon, stiker, atau foto sisipan.
struct ObjectAddView: View {
    @ObservedObject var vm: EditorViewModel
    let kind: ObjectToolKind
    @Binding var selectedID: UUID?
    let onClose: () -> Void

    @ObservedObject private var settings = AppSettings.shared
    @State private var category: StickerCategory = StickerCategory.hats
    @State private var showEmoji = false
    @State private var showPhotoPicker = false
    @State private var pickerItem: PhotosPickerItem? = nil
    @State private var showCutouts = false

    static let phrases: [String] = [
        "Happy Birthday!", "I Love You", "Selamat Ulang Tahun!", "Terima Kasih", "Selamat Pagi",
        "Sahabat Selamanya", "Good Vibes Only", "Congratulations!", "Selamat!", "Miss You",
        "Liburan!", "Mantap!", "Semangat!", "Kangen", "Best Day Ever", "Love Life"
    ]

    private func add(_ object: CanvasObject, label: String) {
        vm.addObject(object, label: label)
        selectedID = object.id
    }

    private func addText(_ string: String, size: Double, x: Double, y: Double, italic: Bool, bold: Bool) {
        var spec = TextSpec()
        spec.string = string
        spec.fontSize = size
        spec.italic = italic
        spec.bold = bold
        var object = CanvasObject(type: ObjectType.text)
        object.text = spec
        object.cx = x
        object.cy = y
        add(object, label: L("Tambah teks"))
    }

    private func addPlainText() {
        addText(L("Teks"), size: 0.09, x: 0.5, y: 0.5, italic: false, bold: true)
    }

    private func addPhrase(_ phrase: String) {
        addText(phrase, size: 0.09, x: 0.5, y: 0.5, italic: false, bold: true)
    }

    private func addSignature() {
        let text = settings.signatureText.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
        if text.isEmpty { return }
        addText(text, size: 0.06, x: 0.76, y: 0.93, italic: true, bold: false)
    }

    private func addDateStamp() {
        let formatter = DateFormatter()
        formatter.dateStyle = DateFormatter.Style.medium
        formatter.timeStyle = DateFormatter.Style.short
        addText(formatter.string(from: Date()), size: 0.045, x: 0.72, y: 0.94, italic: false, bold: false)
    }

    private func addBubble(_ style: BubbleStyle) {
        var spec = BubbleSpec()
        spec.style = style
        spec.shape = BubbleShape.round
        if style == BubbleStyle.scream {
            spec.text.string = "Wow!"
            spec.text.bold = true
        }
        var object = CanvasObject(type: ObjectType.bubble)
        object.bubble = spec
        object.cx = 0.5
        object.cy = 0.35
        add(object, label: L("Tambah balon"))
    }

    private func addSticker(id: String, emoji: Bool) {
        var object = CanvasObject(type: ObjectType.sticker)
        object.sticker = StickerSpec(id: id, isEmoji: emoji)
        add(object, label: L("Tambah stiker"))
    }

    // MARK: Teks

    private var textAdd: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ChipButton(title: L("Tambah teks"), icon: "textformat", active: true) {
                        addPlainText()
                    }
                    ChipButton(title: L("Tanggal & jam"), icon: "calendar") {
                        addDateStamp()
                    }
                }
                .padding(.horizontal, 12)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(ObjectAddView.phrases, id: \.self) { phrase in
                        ChipButton(title: phrase) {
                            addPhrase(phrase)
                        }
                    }
                }
                .padding(.horizontal, 12)
            }
            HStack(spacing: 8) {
                TextField(L("Tanda tangan"), text: $settings.signatureText)
                    .textFieldStyle(.roundedBorder)
                ChipButton(title: L("Tambah"), icon: "signature") {
                    addSignature()
                }
            }
            .padding(.horizontal, 16)
        }
    }

    // MARK: Balon

    private func bubbleButton(_ style: BubbleStyle, title: String, icon: String) -> some View {
        return Button {
            addBubble(style)
        } label: {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 24))
                    .frame(height: 28)
                Text(title)
                    .font(.caption)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(Color.gray.opacity(0.2))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
    }

    private var bubbleAdd: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                bubbleButton(BubbleStyle.speech, title: L("Bicara"), icon: "bubble.left.fill")
                bubbleButton(BubbleStyle.thought, title: L("Pikiran"), icon: "cloud.fill")
                bubbleButton(BubbleStyle.scream, title: L("Teriak"), icon: "exclamationmark.bubble.fill")
                bubbleButton(BubbleStyle.whisper, title: L("Bisik"), icon: "ellipsis.bubble.fill")
            }
            .padding(.horizontal, 16)
            Text(L("Setelah ditambah, seret titik kuning untuk mengarahkan ekor balon."))
                .font(.footnote)
                .foregroundStyle(Color.secondary)
                .padding(.horizontal, 16)
        }
    }

    // MARK: Stiker

    private var stickerRows: [GridItem] {
        return [GridItem(.fixed(56), spacing: 10), GridItem(.fixed(56), spacing: 10)]
    }

    private func thumbnail(_ id: String) -> some View {
        return ZStack {
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.gray.opacity(0.2))
            if let image = StickerLibrary.thumbnail(id: id) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .padding(4)
            }
        }
        .frame(width: 56, height: 56)
    }

    private var stickerGrid: some View {
        return LazyHGrid(rows: stickerRows, spacing: 10) {
            ForEach(StickerLibrary.stickers(in: category)) { def in
                Button {
                    addSticker(id: def.id, emoji: false)
                } label: {
                    thumbnail(def.id)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(L(def.name)))
            }
        }
        .padding(.horizontal, 12)
    }

    private var emojiGrid: some View {
        return LazyHGrid(rows: stickerRows, spacing: 10) {
            ForEach(StickerLibrary.emoji, id: \.self) { symbol in
                Button {
                    addSticker(id: symbol, emoji: true)
                } label: {
                    Text(symbol)
                        .font(.system(size: 36))
                        .frame(width: 56, height: 56)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(symbol))
            }
        }
        .padding(.horizontal, 12)
    }

    private var stickerAdd: some View {
        VStack(spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(StickerCategory.allCases) { cat in
                        ChipButton(title: cat.title, active: !showEmoji && category == cat) {
                            category = cat
                            showEmoji = false
                        }
                    }
                    ChipButton(title: L("Emoji"), active: showEmoji) {
                        showEmoji = true
                    }
                }
                .padding(.horizontal, 12)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                if showEmoji {
                    emojiGrid
                } else {
                    stickerGrid
                }
            }
            .frame(height: 124)
        }
    }

    // MARK: Foto sisipan

    private func insertPicked(url: URL) {
        vm.insertImage(from: url) { newID in
            if let id = newID {
                selectedID = id
            }
        }
    }

    private func insertCutout(_ item: CutoutItem) {
        vm.insertImage(from: item.url) { newID in
            if let id = newID {
                selectedID = id
            }
        }
    }

    private var photoAdd: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                ChipButton(title: L("Pilih foto"), icon: "photo.on.rectangle", active: true) {
                    showPhotoPicker = true
                }
                ChipButton(title: L("Album Cutouts"), icon: "scissors") {
                    showCutouts = true
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            Text(L("Foto kedua atau potongan dari album Cutouts disisipkan sebagai objek. Geser, cubit, dan putar di kanvas; pilih mode campur setelah disisipkan."))
                .font(.footnote)
                .foregroundStyle(Color.secondary)
                .padding(.horizontal, 16)
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $pickerItem, matching: .images)
        .onChange(of: pickerItem) { newItem in
            guard let item = newItem else { return }
            pickerItem = nil
            vm.isBusy = true
            Task {
                let file = try? await item.loadTransferable(type: PickedImageFile.self)
                await MainActor.run {
                    vm.isBusy = false
                    if let f = file {
                        insertPicked(url: f.url)
                    } else {
                        vm.noticeText = L("Foto tidak bisa dibuka. Coba foto lain.")
                    }
                }
            }
        }
        .sheet(isPresented: $showCutouts) {
            CutoutAlbumView { item in
                insertCutout(item)
            }
        }
    }

    // MARK: Badan

    private var doneRow: some View {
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

    var body: some View {
        VStack(spacing: 8) {
            switch kind {
            case .text:
                textAdd
            case .bubble:
                bubbleAdd
            case .sticker:
                stickerAdd
            case .photo:
                photoAdd
            }
            doneRow
        }
    }
}
