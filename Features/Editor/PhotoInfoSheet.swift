import SwiftUI
import MapKit
import UIKit

/// Peta kecil dengan satu penanda di lokasi foto. Ubin peta diambil dari internet.
struct PhotoLocationMap: UIViewRepresentable {
    let point: GeoPoint

    final class Coordinator {
        var shown: GeoPoint? = nil
    }

    func makeCoordinator() -> Coordinator {
        return Coordinator()
    }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.isRotateEnabled = false
        map.isPitchEnabled = false
        map.showsUserLocation = false
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        // Jangan mengembalikan peta ke titik awal setiap kali tampilan induk diperbarui.
        if context.coordinator.shown == point { return }
        context.coordinator.shown = point
        map.removeAnnotations(map.annotations)
        let coordinate = CLLocationCoordinate2D(latitude: point.latitude, longitude: point.longitude)
        let pin = MKPointAnnotation()
        pin.coordinate = coordinate
        map.addAnnotation(pin)
        let region = MKCoordinateRegion(center: coordinate, latitudinalMeters: 1500, longitudinalMeters: 1500)
        map.setRegion(region, animated: false)
    }
}

/// Satu baris "judul ..... nilai".
private struct InfoRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
            Spacer(minLength: 12)
            Text(value)
                .foregroundStyle(Color.secondary)
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Lembar "Data foto": lokasi di peta, keterangan pemotretan, dan tombol hapus geotag.
struct PhotoInfoSheet: View {
    @ObservedObject var vm: EditorViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var metadata: PhotoMetadata? = nil
    @State private var location: GeoPoint? = nil
    @State private var loaded = false
    @State private var askRemove = false
    @State private var removing = false
    @State private var message: String? = nil

    private func reload() {
        vm.loadPhotoMetadata { meta in
            metadata = meta
            location = meta?.location ?? vm.recordedLocation
            loaded = true
        }
    }

    private func removeGeotag() {
        removing = true
        message = nil
        vm.removeGeotag { outcome in
            removing = false
            switch outcome {
            case GeotagOutcome.removed:
                message = L("Lokasi sudah dihapus dari foto ini.")
            case GeotagOutcome.nothingToRemove:
                message = L("Foto ini tidak memiliki data lokasi.")
            case GeotagOutcome.failed:
                message = L("Gagal menghapus lokasi dari foto ini.")
            }
            reload()
        }
    }

    private func dateText(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        f.timeZone = TimeZone(secondsFromGMT: 0)
        return f.string(from: date)
    }

    private func sizeText(_ bytes: Int64) -> String {
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    // MARK: Bagian lembar

    @ViewBuilder
    private var locationSection: some View {
        Section(L("Lokasi")) {
            if let point = location {
                PhotoLocationMap(point: point)
                    .frame(height: 220)
                    .listRowInsets(EdgeInsets())
                    .accessibilityLabel(Text(L("Peta lokasi foto")))
                InfoRow(title: L("Koordinat"), value: point.text)
                if let altitude = metadata?.altitudeText {
                    InfoRow(title: L("Ketinggian"), value: altitude)
                }
                Text(L("Peta memerlukan koneksi internet."))
                    .font(.footnote)
                    .foregroundStyle(Color.secondary)
                Button {
                    UIPasteboard.general.string = point.text
                    message = L("Koordinat disalin.")
                } label: {
                    Label(L("Salin koordinat"), systemImage: "doc.on.doc")
                }
                Button {
                    if let url = point.mapsURL(label: L("Lokasi foto")) {
                        openURL(url)
                    }
                } label: {
                    Label(L("Buka di Peta"), systemImage: "map")
                }
                Button(role: .destructive) {
                    askRemove = true
                } label: {
                    Label(L("Hapus geotag"), systemImage: "location.slash")
                }
                .disabled(removing || vm.isExporting)
            } else if loaded {
                Text(L("Foto ini tidak memiliki data lokasi."))
                    .foregroundStyle(Color.secondary)
            } else {
                ProgressView()
            }
        }
    }

    @ViewBuilder
    private func detailsSection(_ m: PhotoMetadata) -> some View {
        Section(L("Foto")) {
            if let type = m.fileType {
                InfoRow(title: L("Jenis berkas"), value: type)
            }
            if let bytes = m.fileSize {
                InfoRow(title: L("Ukuran berkas"), value: sizeText(bytes))
            }
            if m.pixelWidth > 0 && m.pixelHeight > 0 {
                InfoRow(title: L("Dimensi"), value: "\(m.pixelWidth) × \(m.pixelHeight)")
            }
            if let date = m.dateTaken {
                InfoRow(title: L("Tanggal foto"), value: dateText(date))
            }
            if let camera = m.cameraText {
                InfoRow(title: L("Kamera"), value: camera)
            }
            if let lens = m.lensModel {
                InfoRow(title: L("Lensa"), value: lens)
            }
            if let summary = m.exposureSummary {
                InfoRow(title: L("Eksposur"), value: summary)
            }
            if !m.hasShootingInfo {
                Text(L("Foto ini tidak memiliki data EXIF."))
                    .foregroundStyle(Color.secondary)
            }
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                locationSection
                if let m = metadata {
                    detailsSection(m)
                } else if loaded {
                    Section {
                        Text(L("Data foto tidak bisa dibaca."))
                            .foregroundStyle(Color.secondary)
                    }
                }
                if let text = message {
                    Section {
                        Text(text)
                    }
                }
                Section {
                    Text(L("Hasil ekspor dari FotoKu tidak membawa data lokasi atau EXIF."))
                        .font(.footnote)
                        .foregroundStyle(Color.secondary)
                }
            }
            .navigationTitle(L("Data foto"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L("Selesai")) {
                        dismiss()
                    }
                }
            }
            .onAppear {
                reload()
            }
            .confirmationDialog(L("Hapus lokasi dari foto ini?"),
                                isPresented: $askRemove,
                                titleVisibility: .visible) {
                Button(L("Hapus geotag"), role: .destructive) {
                    removeGeotag()
                }
                Button(L("Batal"), role: .cancel) { }
            } message: {
                Text(L("Lokasi dihapus dari salinan foto di proyek ini. Foto asli di galeri Anda tidak berubah. Ini tidak bisa diurungkan."))
            }
        }
        .presentationDetents([.medium, .large])
    }
}
