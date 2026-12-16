import SwiftUI

/// Favorit dan efek yang terakhir dipakai (disimpan di UserDefaults).
final class EffectPrefs: ObservableObject {
    static let shared = EffectPrefs()

    @Published private(set) var favorites: [String]
    @Published private(set) var recents: [String]

    init() {
        let d = UserDefaults.standard
        favorites = d.stringArray(forKey: "effectFavorites") ?? []
        recents = d.stringArray(forKey: "effectRecents") ?? []
    }

    func isFavorite(_ id: String) -> Bool {
        return favorites.contains(id)
    }

    func toggleFavorite(_ id: String) {
        if let index = favorites.firstIndex(of: id) {
            favorites.remove(at: index)
        } else {
            favorites.append(id)
        }
        UserDefaults.standard.set(favorites, forKey: "effectFavorites")
    }

    func markUsed(_ id: String) {
        recents.removeAll(where: { $0 == id })
        recents.insert(id, at: 0)
        if recents.count > 8 {
            recents.removeLast(recents.count - 8)
        }
        UserDefaults.standard.set(recents, forKey: "effectRecents")
    }
}

/// Panel efek instan: pilih efek, atur kekuatan (dan warna/posisi bila perlu), lalu terapkan.
struct EffectsPanel: View {
    @ObservedObject var vm: EditorViewModel
    @ObservedObject private var prefs = EffectPrefs.shared
    let onClose: () -> Void

    @State private var filter = 0
    @State private var category = FilterLibrary.categories[0]
    @State private var params: EffectParams? = nil

    private var visibleEffects: [EffectDef] {
        if filter == 1 {
            return prefs.favorites.compactMap { FilterLibrary.def(for: $0) }
        }
        if filter == 2 {
            return prefs.recents.compactMap { FilterLibrary.def(for: $0) }
        }
        return FilterLibrary.effects(in: category)
    }

    private var currentDef: EffectDef? {
        guard let p = params else { return nil }
        return FilterLibrary.def(for: p.id)
    }

    private func select(_ def: EffectDef) {
        let p = FilterLibrary.defaultParams(for: def)
        params = p
        vm.setPending(EditStep.applyingEffect(p))
    }

    private func update(_ change: (inout EffectParams) -> Void) {
        guard var p = params else { return }
        change(&p)
        params = p
        vm.setPending(EditStep.applyingEffect(p))
    }

    private var strengthBinding: Binding<Double> {
        return Binding<Double>(
            get: { return params?.strength ?? 1.0 },
            set: { v in update { $0.strength = v } })
    }

    private var centerXBinding: Binding<Double> {
        return Binding<Double>(
            get: { return params?.centerX ?? 0.5 },
            set: { v in update { $0.centerX = v } })
    }

    private var centerYBinding: Binding<Double> {
        return Binding<Double>(
            get: { return params?.centerY ?? 0.5 },
            set: { v in update { $0.centerY = v } })
    }

    private var colorBinding: Binding<Color> {
        return Binding<Color>(
            get: { return (params?.color ?? RGBAColor.white).swiftUIColor },
            set: { c in update { $0.color = RGBAColor(swiftUI: c) } })
    }

    private var color2Binding: Binding<Color> {
        return Binding<Color>(
            get: { return (params?.color2 ?? RGBAColor.black).swiftUIColor },
            set: { c in update { $0.color2 = RGBAColor(swiftUI: c) } })
    }

    private func chip(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        return Button(action: action) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(active ? Color.accentColor : Color.gray.opacity(0.25))
                .foregroundStyle(active ? Color.white : Color.primary)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        VStack(spacing: 8) {
            Picker("", selection: $filter) {
                Text(L("Semua")).tag(0)
                Text(L("Favorit")).tag(1)
                Text(L("Terakhir")).tag(2)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)

            if filter == 0 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(FilterLibrary.categories, id: \.self) { name in
                            chip(L(name), active: category == name) { category = name }
                        }
                    }
                    .padding(.horizontal, 12)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if visibleEffects.isEmpty {
                        Text(L("Belum ada efek di daftar ini."))
                            .font(.footnote)
                            .foregroundStyle(Color.secondary)
                    }
                    ForEach(visibleEffects) { def in
                        chip(L(def.name), active: params?.id == def.id) { select(def) }
                    }
                }
                .padding(.horizontal, 12)
            }

            if let def = currentDef, params != nil {
                VStack(spacing: 6) {
                    HStack {
                        Text(L(def.name)).font(.subheadline.weight(.semibold))
                        Spacer()
                        Button {
                            prefs.toggleFavorite(def.id)
                        } label: {
                            Image(systemName: prefs.isFavorite(def.id) ? "star.fill" : "star")
                        }
                        .accessibilityLabel(Text(L("Favorit")))
                    }
                    HStack {
                        Text(L("Kekuatan")).font(.footnote)
                        Slider(value: strengthBinding, in: 0...1)
                    }
                    if def.usesColor || def.usesColor2 {
                        HStack {
                            if def.usesColor {
                                ColorPicker(L("Warna 1"), selection: colorBinding, supportsOpacity: false)
                            }
                            if def.usesColor2 {
                                ColorPicker(L("Warna 2"), selection: color2Binding, supportsOpacity: false)
                            }
                        }
                        .font(.footnote)
                    }
                    if def.usesCenter {
                        HStack {
                            Text(L("Posisi X")).font(.footnote)
                            Slider(value: centerXBinding, in: 0...1)
                        }
                        HStack {
                            Text(L("Posisi Y")).font(.footnote)
                            Slider(value: centerYBinding, in: 0...1)
                        }
                    }
                }
                .padding(.horizontal, 16)
            }

            HStack {
                Button(L("Batal")) {
                    vm.setPending(nil)
                    onClose()
                }
                Spacer()
                Button(L("Terapkan")) {
                    if let p = params {
                        prefs.markUsed(p.id)
                        vm.commit(EditStep.applyingEffect(p),
                                  label: L("Efek") + ": " + FilterLibrary.displayName(for: p.id))
                    } else {
                        vm.setPending(nil)
                    }
                    onClose()
                }
                .font(.body.weight(.semibold))
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 6)
        }
        .padding(.top, 10)
        .background(.ultraThinMaterial)
    }
}
