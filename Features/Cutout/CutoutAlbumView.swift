import SwiftUI

/// Gambar kecil satu potongan; dimuat di latar supaya daftar tetap lancar.
struct CutoutThumbnailView: View {
    let item: CutoutItem
    @State private var image: UIImage? = nil

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.gray.opacity(0.18))
            if let img = image {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFit()
                    .padding(6)
            } else {
                Image(systemName: "scissors")
                    .font(.system(size: 26))
                    .foregroundStyle(Color.secondary)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .onAppear { load() }
    }

    private func load() {
        let url = item.thumbnailURL
        let fallback = item.url
        DispatchQueue.global(qos: .utility).async {
            var loaded = UIImage(contentsOfFile: url.path)
            if loaded == nil, let cg = ImageLoader.thumbnail(url: fallback, maxPixel: 256) {
                loaded = UIImage(cgImage: cg)
            }
            DispatchQueue.main.async {
                image = loaded
            }
        }
    }
}

/// Penjelajah album Cutouts: ketuk potongan untuk menyisipkannya ke foto yang sedang dibuka,
/// tekan lama untuk menghapusnya dari album.
struct CutoutAlbumView: View {
    let onPick: (CutoutItem) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var items: [CutoutItem] = []
    @State private var pendingDelete: CutoutItem? = nil

    private let columns = [GridItem(.adaptive(minimum: 96, maximum: 150), spacing: 12)]

    private func reload() {
        let store = CutoutStore.shared
        DispatchQueue.global(qos: .userInitiated).async {
            let list = store.list()
            DispatchQueue.main.async {
                items = list
            }
        }
    }

    private var emptyView: some View {
        VStack(spacing: 10) {
            Image(systemName: "scissors")
                .font(.system(size: 40))
                .foregroundStyle(Color.secondary)
            Text(L("Belum ada potongan di album."))
                .font(.headline)
            Text(L("Buat potongan dengan alat Potong latar, lalu pilih Simpan ke Cutouts."))
                .font(.footnote)
                .foregroundStyle(Color.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(28)
    }

    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(items) { item in
                    Button {
                        onPick(item)
                        dismiss()
                    } label: {
                        CutoutThumbnailView(item: item)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button(role: .destructive) {
                            pendingDelete = item
                        } label: {
                            Label(L("Hapus"), systemImage: "trash")
                        }
                    }
                    .accessibilityLabel(Text(L("Potongan")))
                    .accessibilityHint(Text(L("Ketuk untuk menyisipkan")))
                }
            }
            .padding(16)
        }
    }

    private var deleteDialogShown: Binding<Bool> {
        return Binding<Bool>(
            get: { return pendingDelete != nil },
            set: { shown in
                if !shown {
                    pendingDelete = nil
                }
            })
    }

    var body: some View {
        NavigationStack {
            Group {
                if items.isEmpty {
                    emptyView
                } else {
                    grid
                }
            }
            .navigationTitle(L("Album Cutouts"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Tutup")) {
                        dismiss()
                    }
                }
            }
        }
        .onAppear { reload() }
        .confirmationDialog(L("Hapus potongan ini dari album?"), isPresented: deleteDialogShown,
                            titleVisibility: .visible) {
            Button(L("Hapus"), role: .destructive) {
                if let target = pendingDelete {
                    CutoutStore.shared.delete(target)
                    items.removeAll(where: { $0.id == target.id })
                }
                pendingDelete = nil
            }
        }
    }
}
