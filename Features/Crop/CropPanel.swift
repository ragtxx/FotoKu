import SwiftUI

/// Panel potong dan luruskan: pilih rasio, kunci proporsi, luruskan dengan slider.
struct CropPanel: View {
    @ObservedObject var vm: EditorViewModel
    @ObservedObject var session: CropSession
    let onClose: () -> Void

    @State private var customW = "1"
    @State private var customH = "1"
    @State private var showCustom = false

    private func previewAngle() {
        if abs(session.angle) < 0.01 {
            vm.setPending(nil)
        } else {
            vm.setPending(EditStep.cropping(CropParams(x: 0, y: 0, w: 1, h: 1, angle: session.angle)))
        }
    }

    private var angleBinding: Binding<Double> {
        return Binding<Double>(
            get: { return session.angle },
            set: { v in
                session.setAngle(v)
                previewAngle()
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

    private var isFreeLike: Bool {
        return session.presetID == "free" || session.presetID == "locked"
    }

    private func isIdentity(_ p: CropParams) -> Bool {
        return p.x < 0.001 && p.y < 0.001 && p.w > 0.999 && p.h > 0.999 && abs(p.angle) < 0.01
    }

    var body: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(CropAspect.presets) { aspect in
                        chip(L(aspect.title), active: session.presetID == aspect.id) {
                            session.select(aspect)
                        }
                    }
                    chip(L("Rasio sendiri..."), active: session.presetID == "custom") {
                        showCustom = true
                    }
                }
                .padding(.horizontal, 12)
            }

            if isFreeLike {
                HStack {
                    Image(systemName: session.isLocked ? "lock.fill" : "lock.open")
                    Toggle(L("Kunci proporsi"), isOn: Binding<Bool>(
                        get: { return session.isLocked },
                        set: { v in session.setLocked(v) }))
                    .font(.footnote)
                }
                .padding(.horizontal, 16)
            }

            HStack {
                Text(L("Luruskan")).font(.footnote)
                Slider(value: angleBinding, in: -30...30)
                Text(String(format: "%.1f°", session.angle))
                    .font(.footnote.monospacedDigit())
                    .frame(width: 52, alignment: .trailing)
            }
            .padding(.horizontal, 16)

            HStack {
                Button(L("Batal")) {
                    vm.setPending(nil)
                    onClose()
                }
                Spacer()
                Button(L("Terapkan")) {
                    let p = session.params()
                    if isIdentity(p) {
                        vm.setPending(nil)
                    } else {
                        vm.commit(EditStep.cropping(p), label: L("Potong"))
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
        .alert(L("Rasio sendiri"), isPresented: $showCustom) {
            TextField(L("Lebar"), text: $customW)
                .keyboardType(.decimalPad)
            TextField(L("Tinggi"), text: $customH)
                .keyboardType(.decimalPad)
            Button(L("Terapkan")) {
                let w = Double(customW.replacingOccurrences(of: ",", with: ".")) ?? 0
                let h = Double(customH.replacingOccurrences(of: ",", with: ".")) ?? 0
                session.selectCustom(width: w, height: h)
            }
            Button(L("Batal"), role: .cancel) { }
        } message: {
            Text(L("Contoh: 7 dan 5 untuk rasio 7:5."))
        }
    }
}
