import UIKit

/// Pengaturan kuas yang dipilih pengguna.
struct BrushSettings: Equatable {
    var kind: StrokeKind = StrokeKind.color
    var color: RGBAColor = RGBAColor(r: 1.0, g: 0.25, b: 0.3)
    var size: Double = 0.04           // diameter, pecahan lebar kanvas
    var hardness: Double = 0.8
    var opacity: Double = 1.0
    var usePressure: Bool = true
}

/// Lapisan penerima sentuhan untuk menggambar. Coretan yang sedang digambar diperlihatkan
/// lewat `CAShapeLayer`; hasil akhirnya digambar oleh `PaintRenderer` pada citra.
final class PaintInputView: UIView {

    var brush = BrushSettings()
    var onStroke: ((StrokeSpec) -> Void)?
    /// Mode ketuk (tongkat ajaib): sentuhan singkat memanggil `onTap` (koordinat 0...1, y ke bawah)
    /// dan tidak menggambar.
    var tapMode = false
    var onTap: ((CGPoint) -> Void)?
    private var tapStartPoint = CGPoint.zero

    private var points: [StrokePoint] = []
    private var currentLayer: CAShapeLayer?
    private var currentPath = UIBezierPath()
    private var trackedTouch: UITouch?
    private var finishedLayers: [CAShapeLayer] = []
    private var cleanupWork: DispatchWorkItem?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor.clear
        isUserInteractionEnabled = false
        isMultipleTouchEnabled = false
        autoresizingMask = [UIView.AutoresizingMask.flexibleWidth, UIView.AutoresizingMask.flexibleHeight]
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: Sentuhan

    private func normalizedPoint(_ touch: UITouch) -> (CGPoint, StrokePoint)? {
        if bounds.width < 2 || bounds.height < 2 { return nil }
        let p = touch.location(in: self)
        var pressure = 1.0
        if brush.usePressure {
            let hasForce = touch.type == UITouch.TouchType.pencil || traitCollection.forceTouchCapability == UIForceTouchCapability.available
            if hasForce && touch.maximumPossibleForce > 0 {
                pressure = min(max(Double(touch.force / touch.maximumPossibleForce), 0.15), 1.0)
            }
        }
        let sp = StrokePoint(x: min(max(Double(p.x / bounds.width), 0.0), 1.0),
                             y: min(max(Double(p.y / bounds.height), 0.0), 1.0),
                             p: pressure)
        return (p, sp)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if trackedTouch != nil { return }
        if tapMode {
            guard let first = touches.first else { return }
            trackedTouch = first
            tapStartPoint = first.location(in: self)
            return
        }
        guard let touch = touches.first, let result = normalizedPoint(touch) else { return }
        trackedTouch = touch
        points = [result.1]
        currentPath = UIBezierPath()
        currentPath.move(to: result.0)
        // Titik tunggal tetap terlihat sebagai noktah.
        currentPath.addLine(to: CGPoint(x: result.0.x + 0.01, y: result.0.y))

        let layer = makeLayer()
        layer.path = currentPath.cgPath
        self.layer.addSublayer(layer)
        currentLayer = layer
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        if tapMode { return }
        guard let tracked = trackedTouch, touches.contains(tracked) else { return }
        var batch: [UITouch] = [tracked]
        if let coalesced = event?.coalescedTouches(for: tracked), !coalesced.isEmpty {
            batch = coalesced
        }
        for touch in batch {
            guard let result = normalizedPoint(touch) else { continue }
            if let last = points.last {
                let dx = (result.1.x - last.x) * Double(bounds.width)
                let dy = (result.1.y - last.y) * Double(bounds.height)
                if dx * dx + dy * dy < 0.5 { continue }
            }
            points.append(result.1)
            currentPath.addLine(to: result.0)
        }
        currentLayer?.path = currentPath.cgPath
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if tapMode {
            guard let tapped = trackedTouch, touches.contains(tapped) else { return }
            trackedTouch = nil
            let p = tapped.location(in: self)
            let dx = p.x - tapStartPoint.x
            let dy = p.y - tapStartPoint.y
            if dx * dx + dy * dy <= 144 && bounds.width > 1 && bounds.height > 1 {
                let nx = min(max(p.x / bounds.width, 0.0), 1.0)
                let ny = min(max(p.y / bounds.height, 0.0), 1.0)
                onTap?(CGPoint(x: nx, y: ny))
            }
            return
        }
        guard let tracked = trackedTouch, touches.contains(tracked) else { return }
        trackedTouch = nil
        guard let layer = currentLayer, !points.isEmpty else {
            currentLayer?.removeFromSuperlayer()
            currentLayer = nil
            points = []
            return
        }
        finishedLayers.append(layer)
        currentLayer = nil
        scheduleCleanup()

        var spec = StrokeSpec()
        spec.kind = brush.kind
        spec.color = brush.color
        spec.size = brush.size
        spec.hardness = brush.hardness
        spec.opacity = brush.opacity
        spec.points = points
        points = []
        onStroke?(spec)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        if tapMode {
            if let tapped = trackedTouch, touches.contains(tapped) {
                trackedTouch = nil
            }
            return
        }
        guard let tracked = trackedTouch, touches.contains(tracked) else { return }
        trackedTouch = nil
        currentLayer?.removeFromSuperlayer()
        currentLayer = nil
        points = []
    }

    // MARK: Lapisan sementara

    private func makeLayer() -> CAShapeLayer {
        let layer = CAShapeLayer()
        layer.fillColor = UIColor.clear.cgColor
        layer.lineCap = CAShapeLayerLineCap.round
        layer.lineJoin = CAShapeLayerLineJoin.round
        layer.lineWidth = max(1.0, CGFloat(brush.size) * bounds.width)
        switch brush.kind {
        case StrokeKind.color:
            layer.strokeColor = brush.color.cgColor
            layer.opacity = Float(brush.opacity)
        case StrokeKind.gray:
            layer.strokeColor = UIColor(white: 0.55, alpha: 1.0).cgColor
            layer.opacity = Float(min(0.75, brush.opacity))
        case StrokeKind.eraser:
            layer.strokeColor = UIColor(white: 1.0, alpha: 1.0).cgColor
            layer.opacity = 0.45
        }
        return layer
    }

    /// Dipanggil saat citra baru sudah tampil: coretan sementara tidak diperlukan lagi.
    func imageDidChange() {
        removeFinishedLayers()
    }

    private func scheduleCleanup() {
        cleanupWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.removeFinishedLayers()
        }
        cleanupWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0, execute: work)
    }

    private func removeFinishedLayers() {
        cleanupWork?.cancel()
        cleanupWork = nil
        for layer in finishedLayers {
            layer.removeFromSuperlayer()
        }
        finishedLayers.removeAll()
    }
}
