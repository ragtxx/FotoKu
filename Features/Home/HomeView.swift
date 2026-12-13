import SwiftUI
import PhotosUI

/// Gambar kecil proyek. Dimuat dari berkas thumb.jpg di latar.
struct ThumbnailView: View {
    let url: URL?
    let version: Date
    @State private var image: UIImage? = nil

    var body: some View {
        ZStack {
            Color.gray.opacity(0.18)
            if let img = image {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "photo")
                    .font(.system(size: 30))
                    .foregroundStyle(Color.secondary)
            }
        }
        .onAppear { load() }
        .onChange(of: version) { _ in load() }
    }

    private func load() {
        guard let url = url else { return }
        DispatchQueue.global(qos: .utility).async {
            let loaded = UIImage(contentsOfFile: url.path)
            DispatchQueue.main.async {
                image = loaded
            }
        }
    }
}

struct ProjectCard: View {
    let project: ProjectSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ThumbnailView(url: project.thumbnailURL, version: project.modifiedAt)
                .aspectRatio(1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text(project.name)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .foregroundStyle(Color.primary)
            Text(project.modifiedAt, style: .date)
                .font(.caption)
                .foregroundStyle(Color.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

struct HomeView: View {
    @StateObject private var vm = HomeViewModel()
    @ObservedObject private var settings = AppSettings.shared

    @State private var path: [UUID] = []
    @State private var showPhotoPicker = false
    @State private var pickerItem: PhotosPickerItem? = nil
    @State private var showCamera = false
    @State private var showBlank = false

    @State private var renameTarget: ProjectSummary? = nil
    @State private var renameText = ""
    @State private var showRename = false
    @State private var deleteTarget: ProjectSummary? = nil
    @State private var showDelete = false
    @State private var showError = false

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 16)]

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 54))
                .foregroundStyle(Color.accentColor)
            Text(L("Belum ada proyek"))
                .font(.title3.weight(.semibold))
            Text(L("Ketuk tombol + untuk memilih foto dari album, mengambil foto, atau membuat kanvas kosong."))
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.secondary)
                .padding(.horizontal, 32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 18) {
                ForEach(vm.projects) { project in
                    NavigationLink(value: project.id) {
                        ProjectCard(project: project)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button {
                            renameTarget = project
                            renameText = project.name
                            showRename = true
                        } label: {
                            Label(L("Ganti nama"), systemImage: "pencil")
                        }
                        Button {
                            vm.duplicate(project)
                        } label: {
                            Label(L("Duplikat"), systemImage: "plus.square.on.square")
                        }
                        Button(role: .destructive) {
                            deleteTarget = project
                            showDelete = true
                        } label: {
                            Label(L("Hapus"), systemImage: "trash")
                        }
                    }
                }
            }
            .padding(16)
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if vm.projects.isEmpty {
                    emptyState
                } else {
                    grid
                }
            }
            .navigationTitle(L("Proyek Saya"))
            .navigationDestination(for: UUID.self) { id in
                EditorView(projectID: id)
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button {
                            showPhotoPicker = true
                        } label: {
                            Label(L("Dari album"), systemImage: "photo")
                        }
                        Button {
                            showCamera = true
                        } label: {
                            Label(L("Kamera"), systemImage: "camera")
                        }
                        Button {
                            showBlank = true
                        } label: {
                            Label(L("Kanvas kosong"), systemImage: "square")
                        }
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 22))
                    }
                    .accessibilityLabel(Text(L("Proyek baru")))
                }
            }
            .overlay {
                if vm.isBusy {
                    ZStack {
                        Color.black.opacity(0.35).ignoresSafeArea()
                        VStack(spacing: 10) {
                            ProgressView()
                            Text(L("Menyiapkan foto..."))
                                .font(.footnote)
                        }
                        .padding(20)
                        .background(.regularMaterial)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
            }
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
                        vm.handlePicked(url: f.url, setting: settings.importSize)
                    } else {
                        vm.errorMessage = L("Foto tidak bisa dibuka. Coba foto lain.")
                    }
                }
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker(onPicked: { url in
                showCamera = false
                vm.handlePicked(url: url, setting: settings.importSize)
            }, onCancel: {
                showCamera = false
            })
            .ignoresSafeArea()
        }
        .sheet(isPresented: $showBlank) {
            NewCanvasSheet { w, h, color in
                vm.createBlank(width: w, height: h, color: color)
            }
        }
        .onChange(of: vm.openProjectID) { newID in
            if let id = newID {
                path.append(id)
                vm.openProjectID = nil
            }
        }
        .onChange(of: vm.errorMessage) { newValue in
            showError = (newValue != nil)
        }
        .onChange(of: path) { newPath in
            if newPath.isEmpty { vm.reload() }
        }
        .onAppear {
            vm.reload()
            vm.prepareDemoIfNeeded()
        }
        .alert(L("Ganti nama"), isPresented: $showRename) {
            TextField(L("Nama proyek"), text: $renameText)
            Button(L("Simpan")) {
                if let target = renameTarget {
                    vm.rename(target.id, to: renameText)
                }
            }
            Button(L("Batal"), role: .cancel) { }
        }
        .alert(L("Hapus proyek?"), isPresented: $showDelete) {
            Button(L("Hapus"), role: .destructive) {
                if let target = deleteTarget {
                    vm.delete(target.id)
                }
            }
            Button(L("Batal"), role: .cancel) { }
        } message: {
            Text(L("Proyek dan semua suntingannya akan dihapus dari perangkat ini."))
        }
        .alert(L("Terjadi masalah"), isPresented: $showError) {
            Button(L("OK"), role: .cancel) {
                vm.errorMessage = nil
            }
        } message: {
            Text(vm.errorMessage ?? "")
        }
        .confirmationDialog(L("Foto ini besar. Pilih ukuran impor:"),
                            isPresented: Binding<Bool>(
                                get: { return vm.askSizeFor != nil },
                                set: { newValue in
                                    if !newValue { vm.askSizeFor = nil }
                                }),
                            titleVisibility: .visible) {
            Button(L("Maksimum (kualitas penuh)")) {
                if let url = vm.askSizeFor { vm.createProject(from: url, option: .maximum) }
            }
            Button(L("Cepat (diperkecil ke 2048 px)")) {
                if let url = vm.askSizeFor { vm.createProject(from: url, option: .fast) }
            }
            Button(L("Batal"), role: .cancel) {
                vm.askSizeFor = nil
            }
        }
    }
}
