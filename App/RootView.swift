import SwiftUI
import PhotosUI

/// Layar awal Fase 1: hanya memilih foto dari album dan menampilkannya.
/// Akan digantikan oleh layar "Proyek Saya" di Fase 2.
struct RootView: View {
    @State private var pickerItem: PhotosPickerItem?
    @State private var pickedImage: UIImage?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                if let pickedImage {
                    Image(uiImage: pickedImage)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .accessibilityLabel(Text("Foto terpilih"))
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 64))
                            .foregroundStyle(Color.accentColor)
                        Text("Pilih foto untuk mulai mengedit")
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                PhotosPicker(selection: $pickerItem, matching: .images) {
                    Label("Pilih Foto", systemImage: "photo")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.accentColor)
                        .foregroundStyle(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(Color.red)
                }
            }
            .padding()
            .navigationTitle("FotoKu")
            .navigationBarTitleDisplayMode(.inline)
        }
        .onChange(of: pickerItem) { newItem in
            guard let newItem else { return }
            Task { await loadImage(from: newItem) }
        }
    }

    @MainActor
    private func loadImage(from item: PhotosPickerItem) async {
        do {
            if let data = try await item.loadTransferable(type: Data.self),
               let image = UIImage(data: data) {
                pickedImage = image
                errorMessage = nil
            } else {
                errorMessage = String(localized: "Foto tidak bisa dibuka.")
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
