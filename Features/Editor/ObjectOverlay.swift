import UIKit

/// Satu objek di atas kanvas (bitmap objek + transformasi).
final class ObjectItemView: UIImageView {
    var contentKey: CanvasObject?
    var renderedWidth: CGFloat = 0
    var naturalSize = CGSize.zero      // piksel kanvas (skala 1)
}

/// Lapisan objek di atas kanvas. Berada di dalam tampilan gambar, sehingga ikut membesar
/// saat kanvas di-zoom. Saat `interactive` aktif: ketuk untuk memilih, seret untuk menggeser,
/// cubit dan putar dengan dua jari, tuas pojok kanan bawah untuk skala + putar, dan tuas kuning
/// di ujung ekor untuk menggeser ekor balon.
final class ObjectOverlayView: UIView, UIGestureRecognizerDelegate {

    // MARK: Data dan panggilan balik

    private(set) var objects: [CanvasObject] = []
    private(set) var selectedID: UUID?

    /// Lebar kanvas dalam piksel (lebar citra pratinjau).
    var canvasPixelWidth: CGFloat = 0 {
        didSet {
            if oldValue != canvasPixelWidth {
                setNeedsLayout()
            }
        }
    }

    var interactive = false {
        didSet {
            if oldValue != interactive {
                isUserInteractionEnabled = interactive
                updateDecorations()
            }
        }
    }

    /// Pencari berkas aset proyek; dibutuhkan untuk menggambar foto sisipan.
    var assets: AssetResolver?

    var onSelect: ((UUID?) -> Void)?
    /// Dipanggil setelah gestur selesai: objek hasil ubahan dan label riwayat.
    var onChange: ((CanvasObject, String) -> Void)?

    // MARK: Tampilan

    private var items: [UUID: ObjectItemView] = [:]
    private let boxLayer = CAShapeLayer()
    private let scaleHandle = UIView()
    private let tailHandle = UIView()

    // MARK: Keadaan gestur

    private var activeGestures = 0
    private var working: CanvasObject?
    private var deferredUpdate: ([CanvasObject], UUID?)?

    private var dragStartCx = 0.0
    private var dragStartCy = 0.0
    private var dragging = false
    private var pinchStartScale = 1.0
    private var rotateStartAngle = 0.0
    private var handleStartVector = CGPoint.zero
    private var handleStartScale = 1.0
    private var handleStartAngle = 0.0

    private var tapRecognizer: UITapGestureRecognizer?
    private var panRecognizer: UIPanGestureRecognizer?
    private var pinchRecognizer: UIPinchGestureRecognizer?
    private var rotationRecognizer: UIRotationGestureRecognizer?

    // MARK: Awal

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor.clear
        isUserInteractionEnabled = false
        isMultipleTouchEnabled = true
        autoresizingMask = [UIView.AutoresizingMask.flexibleWidth, UIView.AutoresizingMask.flexibleHeight]

        boxLayer.fillColor = UIColor.clear.cgColor
        boxLayer.strokeColor = UIColor.white.cgColor
        boxLayer.lineWidth = 1.5
        boxLayer.lineDashPattern = [6, 4]
        boxLayer.shadowColor = UIColor.black.cgColor
        boxLayer.shadowOpacity = 0.9
        boxLayer.shadowRadius = 1.5
        boxLayer.shadowOffset = CGSize.zero
        boxLayer.zPosition = 1000
        boxLayer.isHidden = true
        layer.addSublayer(boxLayer)

        configureHandle(scaleHandle, fill: UIColor.white, symbol: "arrow.up.left.and.arrow.down.right")
        scaleHandle.isAccessibilityElement = true
        scaleHandle.accessibilityLabel = L("Ubah ukuran dan putar")
        configureHandle(tailHandle, fill: UIColor(red: 1.0, green: 0.82, blue: 0.2, alpha: 1.0), symbol: nil)
        tailHandle.isAccessibilityElement = true
        tailHandle.accessibilityLabel = L("Geser ekor balon")
        addSubview(scaleHandle)
        addSubview(tailHandle)

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        tap.delegate = self
        addGestureRecognizer(tap)
        tapRecognizer = tap

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.maximumNumberOfTouches = 1
        pan.delegate = self
        addGestureRecognizer(pan)
        panRecognizer = pan

        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        pinch.delegate = self
        addGestureRecognizer(pinch)
        pinchRecognizer = pinch

        let rotation = UIRotationGestureRecognizer(target: self, action: #selector(handleRotation(_:)))
        rotation.delegate = self
        addGestureRecognizer(rotation)
        rotationRecognizer = rotation

        let scalePan = UIPanGestureRecognizer(target: self, action: #selector(handleScalePan(_:)))
        scalePan.delegate = self
        scaleHandle.addGestureRecognizer(scalePan)

        let tailPan = UIPanGestureRecognizer(target: self, action: #selector(handleTailPan(_:)))
        tailPan.delegate = self
        tailHandle.addGestureRecognizer(tailPan)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func configureHandle(_ view: UIView, fill: UIColor, symbol: String?) {
        view.bounds = CGRect(x: 0, y: 0, width: 30, height: 30)
        view.backgroundColor = fill
        view.layer.cornerRadius = 15
        view.layer.borderWidth = 2
        view.layer.borderColor = UIColor(red: 0.13, green: 0.11, blue: 0.20, alpha: 1.0).cgColor
        view.layer.shadowColor = UIColor.black.cgColor
        view.layer.shadowOpacity = 0.35
        view.layer.shadowRadius = 2
        view.layer.shadowOffset = CGSize(width: 0, height: 1)
        view.isHidden = true
        if let name = symbol, let image = UIImage(systemName: name) {
            let icon = UIImageView(image: image)
            icon.tintColor = UIColor(red: 0.13, green: 0.11, blue: 0.20, alpha: 1.0)
            icon.contentMode = UIView.ContentMode.scaleAspectFit
            icon.frame = CGRect(x: 6, y: 6, width: 18, height: 18)
            view.addSubview(icon)
        }
    }

    // MARK: Pembaruan dari luar

    func update(objects newObjects: [CanvasObject], selectedID newSelected: UUID?) {
        if activeGestures > 0 {
            deferredUpdate = (newObjects, newSelected)
            return
        }
        objects = newObjects
        selectedID = newSelected
        syncItems()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if activeGestures == 0 {
            syncItems()
        }
    }

    private var unit: CGFloat {
        if canvasPixelWidth <= 1 { return 0 }
        return bounds.width / canvasPixelWidth
    }

    private func object(id: UUID) -> CanvasObject? {
        return objects.first(where: { $0.id == id })
    }

    // MARK: Sinkronisasi tampilan

    private func syncItems() {
        if bounds.width < 2 || bounds.height < 2 || canvasPixelWidth < 2 {
            return
        }
        var seen = Set<UUID>()
        for object in objects {
            seen.insert(object.id)
            let item: ObjectItemView
            if let existing = items[object.id] {
                item = existing
            } else {
                item = ObjectItemView()
                item.contentMode = UIView.ContentMode.scaleToFill
                item.isUserInteractionEnabled = false
                items[object.id] = item
                insertSubview(item, belowSubview: scaleHandle)
            }
            refreshItem(item, with: object)
        }
        let stale = items.keys.filter { !seen.contains($0) }
        for id in stale {
            items[id]?.removeFromSuperview()
            items.removeValue(forKey: id)
        }
        for object in objects {
            if let item = items[object.id] {
                bringSubviewToFront(item)
            }
        }
        bringSubviewToFront(scaleHandle)
        bringSubviewToFront(tailHandle)
        updateDecorations()
    }

    /// Menggambar ulang bitmap bila isinya berubah, lalu menata posisi.
    private func refreshItem(_ item: ObjectItemView, with object: CanvasObject) {
        let key = ObjectRenderer.contentKey(object)
        if item.contentKey != key || item.renderedWidth != canvasPixelWidth || item.image == nil {
            if let image = ObjectRenderer.render(object, canvasWidth: canvasPixelWidth, pixelScale: 1.0, assets: assets) {
                item.image = image
                item.naturalSize = image.size
            }
            item.contentKey = key
            item.renderedWidth = canvasPixelWidth
        }
        layoutItem(item, object)
    }

    private func layoutItem(_ item: ObjectItemView, _ object: CanvasObject) {
        let u = unit
        let w = max(1.0, item.naturalSize.width * u)
        let h = max(1.0, item.naturalSize.height * u)
        item.bounds = CGRect(x: 0, y: 0, width: w, height: h)
        item.center = CGPoint(x: CGFloat(object.cx) * bounds.width, y: CGFloat(object.cy) * bounds.height)
        let s = CGFloat(object.scale)
        item.transform = CGAffineTransform(scaleX: s, y: s).rotated(by: CGFloat(object.rotation))
        item.alpha = CGFloat(object.opacity)
        applyBlendLook(item, object)
    }

    /// Pratinjau mode campur foto sisipan lewat filter komposit Core Animation. Bila filter tidak
    /// dikenal sistem, tampilan tetap normal; hasil akhir (Terapkan dan ekspor) dihitung Core Image.
    private func applyBlendLook(_ item: ObjectItemView, _ object: CanvasObject) {
        var name: String? = nil
        if object.type == ObjectType.image, let spec = object.image {
            switch spec.blend {
            case .multiply: name = "multiplyBlendMode"
            case .add: name = "plusL"
            case .normal, .replace: name = nil
            }
        }
        let current = item.layer.compositingFilter as? String
        if current != name {
            item.layer.compositingFilter = name
        }
    }

    // MARK: Geometri

    private func centerPoint(of object: CanvasObject) -> CGPoint {
        return CGPoint(x: CGFloat(object.cx) * bounds.width, y: CGFloat(object.cy) * bounds.height)
    }

    /// Titik lokal (relatif terhadap pusat objek, satuan titik layar tanpa skala) ke koordinat lapisan.
    private func toOverlay(_ local: CGPoint, _ object: CanvasObject) -> CGPoint {
        let s = CGFloat(object.scale)
        let angle = CGFloat(object.rotation)
        let x = local.x * s
        let y = local.y * s
        let rx = x * cos(angle) - y * sin(angle)
        let ry = x * sin(angle) + y * cos(angle)
        let c = centerPoint(of: object)
        return CGPoint(x: c.x + rx, y: c.y + ry)
    }

    /// Kebalikannya: titik di lapisan ke koordinat lokal objek.
    private func toLocal(_ point: CGPoint, _ object: CanvasObject) -> CGPoint {
        let c = centerPoint(of: object)
        let dx = point.x - c.x
        let dy = point.y - c.y
        let angle = CGFloat(object.rotation)
        let s = max(0.0001, CGFloat(object.scale))
        let lx = (dx * cos(angle) + dy * sin(angle)) / s
        let ly = (-dx * sin(angle) + dy * cos(angle)) / s
        return CGPoint(x: lx, y: ly)
    }

    private func halfSize(of object: CanvasObject) -> CGSize {
        if let item = items[object.id] {
            return CGSize(width: item.naturalSize.width * unit / 2.0, height: item.naturalSize.height * unit / 2.0)
        }
        return CGSize.zero
    }

    private func hit(_ object: CanvasObject, at point: CGPoint, margin: CGFloat) -> Bool {
        let half = halfSize(of: object)
        if half.width <= 0 { return false }
        let local = toLocal(point, object)
        return abs(local.x) <= half.width + margin && abs(local.y) <= half.height + margin
    }

    private func topObject(at point: CGPoint) -> UUID? {
        for object in objects.reversed() {
            if hit(object, at: point, margin: 4) {
                return object.id
            }
        }
        return nil
    }

    // MARK: Hiasan pilihan

    private func updateDecorations() {
        guard interactive, let id = selectedID, let object = (working?.id == id ? working : self.object(id: id)) else {
            boxLayer.isHidden = true
            scaleHandle.isHidden = true
            tailHandle.isHidden = true
            return
        }
        updateDecorations(for: object)
    }

    private func updateDecorations(for object: CanvasObject) {
        let half = halfSize(of: object)
        if half.width <= 0 {
            boxLayer.isHidden = true
            scaleHandle.isHidden = true
            tailHandle.isHidden = true
            return
        }
        let tl = toOverlay(CGPoint(x: -half.width, y: -half.height), object)
        let tr = toOverlay(CGPoint(x: half.width, y: -half.height), object)
        let br = toOverlay(CGPoint(x: half.width, y: half.height), object)
        let bl = toOverlay(CGPoint(x: -half.width, y: half.height), object)
        let path = UIBezierPath()
        path.move(to: tl)
        path.addLine(to: tr)
        path.addLine(to: br)
        path.addLine(to: bl)
        path.close()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        boxLayer.path = path.cgPath
        boxLayer.isHidden = false
        CATransaction.commit()

        scaleHandle.center = br
        scaleHandle.isHidden = false

        if object.type == ObjectType.bubble, let bubble = object.bubble, canvasPixelWidth > 1 {
            let layout = BubbleLayout.compute(bubble, canvasWidth: canvasPixelWidth)
            let local = CGPoint(x: layout.tip.x * unit, y: layout.tip.y * unit)
            tailHandle.center = toOverlay(local, object)
            tailHandle.isHidden = false
        } else {
            tailHandle.isHidden = true
        }
    }

    // MARK: Gestur: awal dan akhir

    private func beginGesture(for id: UUID) -> Bool {
        if activeGestures == 0 {
            guard let obj = object(id: id) else { return false }
            working = obj
        }
        activeGestures += 1
        return true
    }

    private func applyLive(_ object: CanvasObject) {
        working = object
        if let item = items[object.id] {
            refreshItem(item, with: object)
        }
        updateDecorations(for: object)
    }

    private func endGesture(label: String) {
        activeGestures = max(0, activeGestures - 1)
        if activeGestures > 0 { return }
        let result = working
        working = nil
        dragging = false
        if let r = result {
            onChange?(r, label)
        }
        if let pendingUpdate = deferredUpdate {
            deferredUpdate = nil
            objects = pendingUpdate.0
            selectedID = pendingUpdate.1
            syncItems()
        }
    }

    // MARK: Gestur

    @objc private func handleTap(_ g: UITapGestureRecognizer) {
        let p = g.location(in: self)
        let id = topObject(at: p)
        selectedID = id
        updateDecorations()
        onSelect?(id)
    }

    @objc private func handlePan(_ g: UIPanGestureRecognizer) {
        switch g.state {
        case UIGestureRecognizer.State.began:
            let p = g.location(in: self)
            var target: UUID? = nil
            if let sid = selectedID, let o = object(id: sid), hit(o, at: p, margin: 8) {
                target = sid
            } else {
                target = topObject(at: p)
            }
            guard let id = target else {
                dragging = false
                return
            }
            if selectedID != id {
                selectedID = id
                onSelect?(id)
            }
            if !beginGesture(for: id) {
                dragging = false
                return
            }
            dragging = true
            dragStartCx = working?.cx ?? 0.5
            dragStartCy = working?.cy ?? 0.5
        case UIGestureRecognizer.State.changed:
            guard dragging, var w = working, bounds.width > 1, bounds.height > 1 else { return }
            let t = g.translation(in: self)
            w.cx = min(max(dragStartCx + Double(t.x / bounds.width), 0.0), 1.0)
            w.cy = min(max(dragStartCy + Double(t.y / bounds.height), 0.0), 1.0)
            applyLive(w)
        case UIGestureRecognizer.State.ended, UIGestureRecognizer.State.cancelled, UIGestureRecognizer.State.failed:
            if dragging {
                dragging = false
                endGesture(label: L("Geser objek"))
            }
        default:
            break
        }
    }

    @objc private func handlePinch(_ g: UIPinchGestureRecognizer) {
        switch g.state {
        case UIGestureRecognizer.State.began:
            guard let sid = selectedID, beginGesture(for: sid) else { return }
            pinchStartScale = working?.scale ?? 1.0
        case UIGestureRecognizer.State.changed:
            guard var w = working else { return }
            w.scale = min(max(pinchStartScale * Double(g.scale), 0.1), 12.0)
            applyLive(w)
        case UIGestureRecognizer.State.ended, UIGestureRecognizer.State.cancelled, UIGestureRecognizer.State.failed:
            if working != nil {
                endGesture(label: L("Ubah ukuran objek"))
            }
        default:
            break
        }
    }

    @objc private func handleRotation(_ g: UIRotationGestureRecognizer) {
        switch g.state {
        case UIGestureRecognizer.State.began:
            guard let sid = selectedID, beginGesture(for: sid) else { return }
            rotateStartAngle = working?.rotation ?? 0
        case UIGestureRecognizer.State.changed:
            guard var w = working else { return }
            w.rotation = ObjectOverlayView.snapped(rotateStartAngle + Double(g.rotation))
            applyLive(w)
        case UIGestureRecognizer.State.ended, UIGestureRecognizer.State.cancelled, UIGestureRecognizer.State.failed:
            if working != nil {
                endGesture(label: L("Putar objek"))
            }
        default:
            break
        }
    }

    /// Menempel ke kelipatan 90 derajat bila sudah sangat dekat.
    static func snapped(_ angle: Double) -> Double {
        let quarter = Double.pi / 2.0
        let nearest = (angle / quarter).rounded() * quarter
        if abs(angle - nearest) < (3.0 * Double.pi / 180.0) {
            return nearest
        }
        return angle
    }

    @objc private func handleScalePan(_ g: UIPanGestureRecognizer) {
        switch g.state {
        case UIGestureRecognizer.State.began:
            guard let sid = selectedID, beginGesture(for: sid), let w = working else { return }
            let c = centerPoint(of: w)
            let p = g.location(in: self)
            handleStartVector = CGPoint(x: p.x - c.x, y: p.y - c.y)
            handleStartScale = w.scale
            handleStartAngle = w.rotation
        case UIGestureRecognizer.State.changed:
            guard var w = working else { return }
            let c = centerPoint(of: w)
            let p = g.location(in: self)
            let v = CGPoint(x: p.x - c.x, y: p.y - c.y)
            let startLength = max(1.0, hypot(handleStartVector.x, handleStartVector.y))
            let length = max(1.0, hypot(v.x, v.y))
            w.scale = min(max(handleStartScale * Double(length / startLength), 0.1), 12.0)
            let delta = atan2(v.y, v.x) - atan2(handleStartVector.y, handleStartVector.x)
            w.rotation = ObjectOverlayView.snapped(handleStartAngle + Double(delta))
            applyLive(w)
        case UIGestureRecognizer.State.ended, UIGestureRecognizer.State.cancelled, UIGestureRecognizer.State.failed:
            if working != nil {
                endGesture(label: L("Ubah ukuran objek"))
            }
        default:
            break
        }
    }

    @objc private func handleTailPan(_ g: UIPanGestureRecognizer) {
        switch g.state {
        case UIGestureRecognizer.State.began:
            guard let sid = selectedID else { return }
            _ = beginGesture(for: sid)
        case UIGestureRecognizer.State.changed:
            guard var w = working, var bubble = w.bubble, canvasPixelWidth > 1, unit > 0 else { return }
            let p = g.location(in: self)
            let local = toLocal(p, w)
            let layout = BubbleLayout.compute(bubble, canvasWidth: canvasPixelWidth)
            let tipX = local.x / unit
            let tipY = local.y / unit
            let tx = Double(tipX / max(1.0, layout.bodySize.width))
            let ty = Double(tipY / max(1.0, layout.bodySize.height))
            bubble.tailX = min(max(tx, -2.5), 2.5)
            bubble.tailY = min(max(ty, -2.5), 2.5)
            w.bubble = bubble
            applyLive(w)
        case UIGestureRecognizer.State.ended, UIGestureRecognizer.State.cancelled, UIGestureRecognizer.State.failed:
            if working != nil {
                endGesture(label: L("Geser ekor balon"))
            }
        default:
            break
        }
    }

    // MARK: UIGestureRecognizerDelegate

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        let isOverlayGesture = gestureRecognizer === tapRecognizer
            || gestureRecognizer === panRecognizer
            || gestureRecognizer === pinchRecognizer
            || gestureRecognizer === rotationRecognizer
        if isOverlayGesture {
            if let v = touch.view, v === scaleHandle || v === tailHandle || v.superview === scaleHandle {
                return false
            }
        }
        return true
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        return true
    }
}
