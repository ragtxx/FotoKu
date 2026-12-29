import SwiftUI
import UIKit

/// Kanvas UIKit: menampilkan gambar dengan zoom (cubit) dan geser. Ketuk dua kali untuk zoom.
/// Di atas gambar ada dua lapisan: objek (teks, balon, stiker) dan penerima coretan kuas.
final class ZoomCanvas: UIScrollView, UIScrollViewDelegate {
    let imageView = UIImageView()
    /// Lapisan merah transparan penanda area terpilih (hanya saat panel Seleksi terbuka).
    let selectionView = UIImageView()
    let overlay = ObjectOverlayView(frame: CGRect.zero)
    let paintInput = PaintInputView(frame: CGRect.zero)
    /// Cincin penanda di atas gambar (mis. titik sumber klon).
    let markerView = UIView()
    private var markerPoint: CGPoint? = nil
    private var lastImageSize = CGSize.zero
    private var lastBoundsSize = CGSize.zero
    private var doubleTapRecognizer: UITapGestureRecognizer?

    /// Matikan zoom dan geser (mis. saat alat potong atau objek aktif).
    var zoomEnabled = true {
        didSet {
            if zoomEnabled == oldValue { return }
            applyInteractionState()
            if !zoomEnabled {
                setZoomScale(1, animated: false)
                contentOffset = CGPoint.zero
                centerContent()
            }
        }
    }

    /// Mode kuas: satu jari menggambar, dua jari menggeser dan mencubit.
    var brushMode = false {
        didSet {
            if brushMode == oldValue { return }
            applyInteractionState()
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        delegate = self
        minimumZoomScale = 1
        maximumZoomScale = 8
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        bouncesZoom = true
        contentInsetAdjustmentBehavior = .never
        backgroundColor = UIColor.clear
        imageView.contentMode = .scaleToFill
        imageView.isUserInteractionEnabled = true
        // Papan catur di belakang gambar: bagian transparan (hasil potong latar) jadi terlihat.
        imageView.backgroundColor = ZoomCanvas.checkerboardColor()
        addSubview(imageView)

        selectionView.contentMode = .scaleToFill
        selectionView.isUserInteractionEnabled = false
        selectionView.isHidden = true
        selectionView.frame = imageView.bounds
        selectionView.autoresizingMask = [UIView.AutoresizingMask.flexibleWidth, UIView.AutoresizingMask.flexibleHeight]
        imageView.addSubview(selectionView)
        overlay.frame = imageView.bounds
        imageView.addSubview(overlay)
        paintInput.frame = imageView.bounds
        imageView.addSubview(paintInput)

        markerView.bounds = CGRect(x: 0, y: 0, width: 30, height: 30)
        markerView.backgroundColor = UIColor.clear
        markerView.isUserInteractionEnabled = false
        markerView.isHidden = true
        markerView.layer.cornerRadius = 15
        markerView.layer.borderWidth = 2
        markerView.layer.borderColor = UIColor.white.cgColor
        markerView.layer.shadowColor = UIColor.black.cgColor
        markerView.layer.shadowOpacity = 0.6
        markerView.layer.shadowRadius = 2
        markerView.layer.shadowOffset = CGSize.zero
        imageView.addSubview(markerView)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
        doubleTapRecognizer = doubleTap
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private static func checkerboardColor() -> UIColor {
        let tile: CGFloat = 12
        let size = CGSize(width: tile * 2, height: tile * 2)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { context in
            UIColor(white: 0.80, alpha: 1.0).setFill()
            context.fill(CGRect(origin: CGPoint.zero, size: size))
            UIColor(white: 0.92, alpha: 1.0).setFill()
            context.fill(CGRect(x: 0, y: 0, width: tile, height: tile))
            context.fill(CGRect(x: tile, y: tile, width: tile, height: tile))
        }
        return UIColor(patternImage: image)
    }

    private func applyInteractionState() {
        isScrollEnabled = zoomEnabled
        pinchGestureRecognizer?.isEnabled = zoomEnabled
        doubleTapRecognizer?.isEnabled = zoomEnabled && !brushMode
        panGestureRecognizer.minimumNumberOfTouches = brushMode ? 2 : 1
        delaysContentTouches = !brushMode
        paintInput.isUserInteractionEnabled = brushMode
    }

    func setSelectionOverlay(_ image: UIImage?) {
        if selectionView.image === image { return }
        selectionView.image = image
        selectionView.isHidden = (image == nil)
        // Coretan sementara tidak diperlukan lagi: lapisan seleksi yang baru sudah menggantikannya.
        paintInput.imageDidChange()
    }

    /// Menaruh cincin penanda di titik `point` (0...1, y ke bawah); nil = sembunyikan.
    func setMarker(_ point: CGPoint?) {
        markerPoint = point
        layoutMarker()
    }

    private func layoutMarker() {
        guard let p = markerPoint else {
            markerView.isHidden = true
            return
        }
        markerView.isHidden = false
        markerView.center = CGPoint(x: p.x * imageView.bounds.width, y: p.y * imageView.bounds.height)
    }

    func setImage(_ image: UIImage?) {
        guard let image = image else {
            imageView.image = nil
            return
        }
        let changed = imageView.image !== image
        imageView.image = image
        overlay.canvasPixelWidth = image.size.width
        if image.size != lastImageSize {
            lastImageSize = image.size
            refit()
        }
        if changed {
            paintInput.imageDidChange()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != lastBoundsSize {
            lastBoundsSize = bounds.size
            refit()
        } else {
            centerContent()
        }
    }

    private func fittedSize() -> CGSize {
        let bw = bounds.width
        let bh = bounds.height
        if lastImageSize.width <= 0 || lastImageSize.height <= 0 || bw <= 0 || bh <= 0 {
            return CGSize.zero
        }
        let scale = min(bw / lastImageSize.width, bh / lastImageSize.height)
        return CGSize(width: lastImageSize.width * scale, height: lastImageSize.height * scale)
    }

    func refit() {
        let size = fittedSize()
        if size == CGSize.zero { return }
        zoomScale = 1
        imageView.frame = CGRect(origin: CGPoint.zero, size: size)
        selectionView.frame = imageView.bounds
        overlay.frame = imageView.bounds
        paintInput.frame = imageView.bounds
        contentSize = size
        centerContent()
        layoutMarker()
    }

    private func centerContent() {
        var frame = imageView.frame
        frame.origin.x = frame.width < bounds.width ? (bounds.width - frame.width) / 2 : 0
        frame.origin.y = frame.height < bounds.height ? (bounds.height - frame.height) / 2 : 0
        imageView.frame = frame
    }

    @objc private func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
        if zoomScale > 1.01 {
            setZoomScale(1, animated: true)
        } else {
            let point = gesture.location(in: imageView)
            let target: CGFloat = 2.5
            let w = bounds.width / target
            let h = bounds.height / target
            zoom(to: CGRect(x: point.x - w / 2, y: point.y - h / 2, width: w, height: h), animated: true)
        }
    }

    // MARK: UIScrollViewDelegate

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        return imageView
    }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        centerContent()
    }
}

/// Pembungkus SwiftUI untuk kanvas.
struct CanvasView: UIViewRepresentable {
    let image: UIImage?
    var zoomEnabled: Bool = true

    /// Objek mengambang (teks, balon, stiker) dan pilihan saat ini.
    var objects: [CanvasObject] = []
    var selectedID: UUID? = nil
    /// Objek bisa disentuh (alat teks/balon/stiker aktif).
    var objectsInteractive: Bool = false
    /// Sembunyikan objek (mis. saat panel potong terbuka dan bingkai gambar berubah).
    var objectsHidden: Bool = false

    var brushActive: Bool = false
    var brush: BrushSettings = BrushSettings()
    /// Lapisan seleksi (merah transparan); nil = tidak tampil.
    var selectionOverlay: UIImage? = nil
    /// Tongkat ajaib aktif: ketukan (bukan coretan) dikirim lewat `onWandTap`.
    var wandMode: Bool = false
    /// Pencari berkas aset proyek (untuk menggambar foto sisipan di lapisan objek).
    var assets: AssetResolver? = nil
    /// Titik penanda (mis. sumber klon), 0...1 dengan y ke bawah; nil = tidak ada.
    var markerPoint: CGPoint? = nil

    var onSelect: ((UUID?) -> Void)? = nil
    var onObjectChange: ((CanvasObject, String) -> Void)? = nil
    var onStroke: ((StrokeSpec) -> Void)? = nil
    var onWandTap: ((CGPoint) -> Void)? = nil

    func makeUIView(context: Context) -> ZoomCanvas {
        return ZoomCanvas(frame: CGRect.zero)
    }

    func updateUIView(_ uiView: ZoomCanvas, context: Context) {
        uiView.zoomEnabled = zoomEnabled
        uiView.brushMode = brushActive
        uiView.setImage(image)
        uiView.setSelectionOverlay(selectionOverlay)
        uiView.setMarker(markerPoint)

        let overlay = uiView.overlay
        overlay.isHidden = objectsHidden
        overlay.interactive = objectsInteractive && !objectsHidden
        overlay.onSelect = onSelect
        overlay.onChange = onObjectChange
        overlay.assets = assets
        overlay.update(objects: objects, selectedID: selectedID)

        let paint = uiView.paintInput
        paint.brush = brush
        paint.onStroke = onStroke
        paint.tapMode = wandMode
        paint.onTap = onWandTap
    }
}
