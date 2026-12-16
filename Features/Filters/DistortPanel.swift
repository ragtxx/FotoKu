import SwiftUI

/// Panel distorsi: pilih jenis, atur kekuatan, jari-jari, dan posisi pusat.
struct DistortPanel: View {
    @ObservedObject var vm: EditorViewModel
    let onClose: () -> Void

    @State private var params = DistortParams(kind: .bulge)

    private func refresh() {
        vm.setPending(EditStep.distorting(params))
    }

    private var amountBinding: Binding<Double> {
        return Binding<Double>(
            get: { return params.amount },
            set: { v in
                params.amount = v
                refresh()
            })
    }

    private var radiusBinding: Binding<Double> {
        return Binding<Double>(
            get: { return params.radius },
            set: { v in
                params.radius = v
                refresh()
            })
    }

    private var centerXBinding: Binding<Double> {
        return Binding<Double>(
            get: { return params.centerX },
            set: { v in
                params.centerX = v
                refresh()
            })
    }

    private var centerYBinding: Binding<Double> {
        return Binding<Double>(
            get: { return params.centerY },
            set: { v in
                params.centerY = v
                refresh()
            })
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
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(DistortKind.allCases, id: \.self) { kind in
                        chip(L(kind.title), active: params.kind == kind) {
                            params.kind = kind
                            refresh()
                        }
                    }
                }
                .padding(.horizontal, 12)
            }

            VStack(spacing: 4) {
                HStack {
                    Text(L("Kekuatan")).font(.footnote)
                    Slider(value: amountBinding, in: -1...1)
                }
                HStack {
                    Text(L("Ukuran")).font(.footnote)
                    Slider(value: radiusBinding, in: 0.1...1.0)
                }
                HStack {
                    Text(L("Posisi X")).font(.footnote)
                    Slider(value: centerXBinding, in: 0...1)
                }
                HStack {
                    Text(L("Posisi Y")).font(.footnote)
                    Slider(value: centerYBinding, in: 0...1)
                }
            }
            .padding(.horizontal, 16)

            HStack {
                Button(L("Batal")) {
                    vm.setPending(nil)
                    onClose()
                }
                Spacer()
                Button(L("Terapkan")) {
                    if abs(params.amount) > 0.001 {
                        vm.commit(EditStep.distorting(params), label: L("Distorsi") + ": " + L(params.kind.title))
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
        .onAppear {
            refresh()
        }
    }
}
