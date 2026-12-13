import Foundation

/// Satu tahap pada riwayat penyuntingan: label + keadaan lengkap setelah tahap itu.
struct HistoryEntry: Identifiable, Equatable {
    let id: UUID
    var label: String
    var state: EditState
    var date: Date
}

/// Tumpukan Undo/Redo. Setiap perintah yang tersimpan berupa keadaan penuh (nilai murah
/// disalin karena struct Swift), sehingga bisa melompat ke tahap mana pun.
struct HistoryStack: Equatable {
    static let maxEntries = 120

    private(set) var entries: [HistoryEntry]
    private(set) var index: Int

    init(initial: EditState, label: String) {
        entries = [HistoryEntry(id: UUID(), label: label, state: initial, date: Date())]
        index = 0
    }

    var current: EditState {
        return entries[index].state
    }

    var canUndo: Bool {
        return index > 0
    }

    var canRedo: Bool {
        return index < entries.count - 1
    }

    /// Menambah tahap baru; tahap "redo" yang tersisa dibuang.
    mutating func push(_ state: EditState, label: String) {
        if index < entries.count - 1 {
            entries.removeSubrange((index + 1)...)
        }
        entries.append(HistoryEntry(id: UUID(), label: label, state: state, date: Date()))
        if entries.count > HistoryStack.maxEntries {
            // Tahap 0 (keadaan awal) selalu dipertahankan.
            entries.remove(at: 1)
        }
        index = entries.count - 1
    }

    @discardableResult
    mutating func undo() -> EditState? {
        guard canUndo else { return nil }
        index -= 1
        return current
    }

    @discardableResult
    mutating func redo() -> EditState? {
        guard canRedo else { return nil }
        index += 1
        return current
    }

    @discardableResult
    mutating func jump(to newIndex: Int) -> EditState? {
        guard newIndex >= 0, newIndex < entries.count else { return nil }
        index = newIndex
        return current
    }

    /// Reset = kembali ke keadaan awal, tetapi tetap bisa di-undo.
    mutating func reset(label: String) {
        push(entries[0].state, label: label)
    }
}
