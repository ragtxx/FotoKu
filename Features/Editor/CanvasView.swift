import SwiftUI
import UIKit

/// Kanvas UIKit: menampilkan gambar dengan zoom (cubit) dan geser. Ketuk dua kali untuk zoom.
final class ZoomCanvas: UIScrollView, UIScrollViewDelegate {
    let imageView = UIImageView()
    private var lastImageSize = CGSize.zero
    private var lastBoundsSize = CGSize.zero
    private var doubleTapRecognizer: UITapGestureRecognizer?

    /// Matikan zoom dan geser (mis. saat alat potong aktif).
    var zoomEnabled = true {
        didSet {
            if zoomEnabled == oldValue { return }
            isScrollEnabled = zoomEnabled
            pinchGestureRecognizer?.isEnabled = zoomEnabled
            doubleTapRecognizer?.isEnabled = zoomEnabled
            if !zoomEnabled {
                setZoomScale(1, animated: false)
                contentOffset = CGPoint.zero
                centerContent()
            }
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
        imageView.isUserInteractionEnabled = false
        addSubview(imageView)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
        doubleTapRecognizer = doubleTap
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setImage(_ image: UIImage?) {
        guard let image = image else {
            imageView.image = nil
            return
        }
        imageView.image = image
        if image.size != lastImageSize {
            lastImageSize = image.size
            refit()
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
        contentSize = size
        centerContent()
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

    func makeUIView(context: Context) -> ZoomCanvas {
        return ZoomCanvas(frame: CGRect.zero)
    }

    func updateUIView(_ uiView: ZoomCanvas, context: Context) {
        uiView.zoomEnabled = zoomEnabled
        uiView.setImage(image)
    }
}
