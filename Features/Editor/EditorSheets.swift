import SwiftUI

/// Daftar riwayat: ketuk tahap mana pun untuk melompat ke sana.
struct HistorySheet: View {
    @ObservedObject var vm: EditorViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(vm.historyEntries.enumerated()), id: \.element.id) { pair in
                    let index = pair.offset
                    let entry = pair.element
                    Button {
                        vm.jump(to: index)
                        dismiss()
                    } label: {
                        HStack {
                            Text(entry.label)
                            Spacer()
                            if index == vm.historyIndex {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                    .foregroundStyle(index > vm.historyIndex ? Color.secondary : Color.primary)
                }
            }
            .navigationTitle(L("Riwayat"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(L("Reset")) {
                        vm.resetAll()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L("Selesai")) {
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Lembar ekspor: format, teks "Dibuat dengan ...", lalu simpan ke Foto, bagikan, atau simpan sebagai berkas.
struct ExportSheet: View {
    @ObservedObject var vm: EditorViewModel
    @ObservedObject private var settings = AppSettings.shared
    @Environment(\.dismiss) private var dismiss

    @State private var message: String? = nil
    @State private var shareURL: URL? = nil
    @State private var fileURL: URL? = nil
    @State private var showShare = false
    @State private var showFile = false

    private enum Target {
        case photos
        case share
        case file
    }

    private func run(_ target: Target) {
        message = nil
        vm.export(format: settings.exportFormat, watermark: settings.watermarkOn) { result in
            switch result {
            case .failure:
                message = L("Gagal mengekspor gambar.")
            case .success(let url):
                switch target {
                case .photos:
                    PhotoSaver.save(fileURL: url) { ok, errorText in
                        message = ok ? L("Tersimpan di aplikasi Foto.") : (errorText ?? L("Gagal menyimpan ke Foto."))
                    }
                case .share:
                    shareURL = url
                    showShare = true
                case .file:
                    fileURL = url
                    showFile = true
                }
            }
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(L("Format")) {
                    Picker(L("Format"), selection: $settings.exportFormat) {
                        ForEach(ExportFormat.allCases) { format in
                            Text(format.title).tag(format)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
                Section {
                    Toggle(L("Tambahkan teks \"Dibuat dengan FotoKu\""), isOn: $settings.watermarkOn)
                }
                Section {
                    Button { run(.photos) } label: {
                        Label(L("Simpan ke Foto"), systemImage: "photo.on.rectangle")
                    }
                    Button { run(.share) } label: {
                        Label(L("Bagikan..."), systemImage: "square.and.arrow.up")
                    }
                    Button { run(.file) } label: {
                        Label(L("Simpan sebagai berkas"), systemImage: "folder")
                    }
                }
                .disabled(vm.isExporting)

                if vm.isExporting {
                    Section {
                        HStack {
                            ProgressView()
                            Text(L("Menyiapkan gambar resolusi penuh..."))
                                .foregroundStyle(Color.secondary)
                        }
                    }
                }
                if let text = message {
                    Section {
                        Text(text)
                    }
                }
            }
            .navigationTitle(L("Ekspor"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L("Selesai")) {
                        dismiss()
                    }
                }
            }
            .sheet(isPresented: $showShare) {
                if let url = shareURL {
                    ShareSheet(items: [url])
                }
            }
            .sheet(isPresented: $showFile) {
                if let url = fileURL {
                    FileExportSheet(url: url)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
