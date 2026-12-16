import SwiftUI

/// Lapisan di atas kanvas untuk menggeser dan mengubah ukuran kotak potong.
/// Kanvas harus dalam keadaan tidak di-zoom (bingkai gambar = aspect-fit di dalam area).
struct CropOverlay: View {
    @ObservedObject var session: CropSession
    let imageSize: CGSize

    @State private var dragHandle: CropHandle? = nil
    @State private var dragStart = CGRect.zero

    private func imageFrame(in container: CGSize) -> CGRect {
        if imageSize.width <= 0 || imageSize.height <= 0 || container.width <= 0 || container.height <= 0 {
            return CGRect.zero
        }
        let scale = min(container.width / imageSize.width, container.height / imageSize.height)
        let w = imageSize.width * scale
        let h = imageSize.height * scale
        return CGRect(x: (container.width - w) / 2, y: (container.height - h) / 2, width: w, height: h)
    }

    private func viewRect(_ frame: CGRect) -> CGRect {
        let r = session.rect
        return CGRect(x: frame.minX + r.minX * frame.width,
                      y: frame.minY + r.minY * frame.height,
                      width: r.width * frame.width,
                      height: r.height * frame.height)
    }

    private func handlePoints(_ r: CGRect) -> [CGPoint] {
        return [
            CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.midX, y: r.minY), CGPoint(x: r.maxX, y: r.minY),
            CGPoint(x: r.maxX, y: r.midY), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.midX, y: r.maxY),
            CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.minX, y: r.midY)
        ]
    }

    var body: some View {
        GeometryReader { geo in
            let frame = imageFrame(in: geo.size)
            let cropRect = viewRect(frame)
            ZStack {
                Path { p in
                    p.addRect(frame)
                    p.addRect(cropRect)
                }
                .fill(Color.black.opacity(0.55), style: FillStyle(eoFill: true))

                Path { p in
                    p.addRect(cropRect)
                }
                .stroke(Color.white, lineWidth: 1.5)

                Path { p in
                    for i in 1...2 {
                        let fx = cropRect.minX + cropRect.width * CGFloat(i) / 3.0
                        p.move(to: CGPoint(x: fx, y: cropRect.minY))
                        p.addLine(to: CGPoint(x: fx, y: cropRect.maxY))
                        let fy = cropRect.minY + cropRect.height * CGFloat(i) / 3.0
                        p.move(to: CGPoint(x: cropRect.minX, y: fy))
                        p.addLine(to: CGPoint(x: cropRect.maxX, y: fy))
                    }
                }
                .stroke(Color.white.opacity(0.45), lineWidth: 0.7)

                ForEach(Array(handlePoints(cropRect).enumerated()), id: \.offset) { item in
                    Circle()
                        .fill(Color.white)
                        .frame(width: 14, height: 14)
                        .shadow(color: Color.black.opacity(0.4), radius: 2)
                        .position(item.element)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if dragHandle == nil {
                            dragHandle = CropMath.hitTest(point: value.startLocation,
                                                          rect: viewRect(frame), corner: 32, edge: 24)
                            dragStart = session.rect
                        }
                        guard let handle = dragHandle, frame.width > 0, frame.height > 0 else { return }
                        let dx = value.translation.width / frame.width
                        let dy = value.translation.height / frame.height
                        session.rect = CropMath.adjust(start: dragStart, handle: handle, dx: dx, dy: dy,
                                                       bounds: session.bounds, ratio: session.normalizedRatio)
                    }
                    .onEnded { _ in
                        dragHandle = nil
                    }
            )
        }
    }
}
