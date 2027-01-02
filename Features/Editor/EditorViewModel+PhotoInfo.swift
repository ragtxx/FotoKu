import Foundation

/// Hasil tombol "Hapus geotag" untuk ditampilkan ke pengguna.
enum GeotagOutcome: Equatable {
    case removed
    case nothingToRemove
    case failed
}

extension EditorViewModel {

    /// Lokasi yang dicatat proyek saat foto diimpor. Bisa ada walau berkas asli sudah tanpa EXIF
    /// (mis. foto yang diperkecil saat impor).
    var recordedLocation: GeoPoint? {
        guard let d = doc, let lat = d.latitude, let lon = d.longitude else { return nil }
        return GeoPoint.validated(latitude: lat, longitude: lon)
    }

    /// Membaca data foto dari berkas asli di latar belakang.
    func loadPhotoMetadata(completion: @escaping (PhotoMetadata?) -> Void) {
        guard let d = doc else {
            completion(nil)
            return
        }
        let url = store.originalURL(for: d)
        DispatchQueue.global(qos: .userInitiated).async {
            let meta = PhotoMetadata.read(url: url)
            DispatchQueue.main.async {
                completion(meta)
            }
        }
    }

    /// Menghapus geotag dari salinan foto di proyek ini dan melupakan lokasi yang tercatat.
    /// Foto di galeri pengguna tidak disentuh.
    func removeGeotag(completion: @escaping (GeotagOutcome) -> Void) {
        guard let d = doc else {
            completion(.failed)
            return
        }
        let url = store.originalURL(for: d)
        let hadRecordedLocation = recordedLocation != nil
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var outcome = GeotagOutcome.failed
            do {
                let result = try GeotagRemover.removeGeotag(at: url)
                if result == GeotagRemovalResult.removed || hadRecordedLocation {
                    outcome = GeotagOutcome.removed
                } else {
                    outcome = GeotagOutcome.nothingToRemove
                }
            } catch {
                outcome = GeotagOutcome.failed
            }
            let finalOutcome = outcome
            DispatchQueue.main.async {
                if finalOutcome != GeotagOutcome.failed {
                    self?.clearRecordedLocation()
                }
                completion(finalOutcome)
            }
        }
    }
}
