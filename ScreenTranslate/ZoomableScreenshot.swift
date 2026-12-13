import SwiftUI
import UIKit

struct ZoomableScreenshot<Canvas: View>: UIViewControllerRepresentable {
    let canvasSize: CGSize
    @ViewBuilder let canvas: () -> Canvas

    func makeUIViewController(context: Context) -> ScreenshotZoomController<Canvas> {
        ScreenshotZoomController(canvas: canvas(), canvasSize: canvasSize)
    }

    func updateUIViewController(_ controller: ScreenshotZoomController<Canvas>, context: Context) {
        controller.update(canvas: canvas(), canvasSize: canvasSize)
    }
}

@MainActor
final class ScreenshotZoomController<Canvas: View>: UIViewController, UIScrollViewDelegate {
    private let scrollView = UIScrollView()
    private let host: UIHostingController<Canvas>
    private var canvasSize: CGSize
    private var laidOutCanvasSize: CGSize = .zero

    init(canvas: Canvas, canvasSize: CGSize) {
        host = UIHostingController(rootView: canvas)
        self.canvasSize = canvasSize
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init(canvas:canvasSize:)") }

    override func loadView() {
        scrollView.delegate = self
        scrollView.minimumZoomScale = 1
        scrollView.maximumZoomScale = 8
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.backgroundColor = .black
        view = scrollView

        addChild(host)
        host.view.backgroundColor = .clear
        scrollView.addSubview(host.view)
        host.didMove(toParent: self)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(zoomAtTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        scrollView.addGestureRecognizer(doubleTap)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if canvasSize != laidOutCanvasSize {
            laidOutCanvasSize = canvasSize
            scrollView.setZoomScale(scrollView.minimumZoomScale, animated: false)
            host.view.frame = CGRect(origin: .zero, size: canvasSize)
            scrollView.contentSize = canvasSize
            centerCanvas()
            scrollView.contentOffset = CGPoint(x: -scrollView.contentInset.left, y: -scrollView.contentInset.top)
        } else {
            centerCanvas()
        }
    }

    func update(canvas: Canvas, canvasSize: CGSize) {
        host.rootView = canvas
        guard self.canvasSize != canvasSize else { return }
        self.canvasSize = canvasSize
        viewIfLoaded?.setNeedsLayout()
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { host.view }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        centerCanvas()
    }

    private func centerCanvas() {
        let horizontal = max(0, (scrollView.bounds.width - scrollView.contentSize.width) / 2)
        let vertical = max(0, (scrollView.bounds.height - scrollView.contentSize.height) / 2)
        let inset = UIEdgeInsets(top: vertical, left: horizontal, bottom: vertical, right: horizontal)
        if scrollView.contentInset != inset {
            scrollView.contentInset = inset
        }
    }

    @objc private func zoomAtTap(_ gesture: UITapGestureRecognizer) {
        if scrollView.zoomScale > scrollView.minimumZoomScale + 0.01 {
            scrollView.setZoomScale(scrollView.minimumZoomScale, animated: true)
            return
        }
        let scale: CGFloat = 3
        let point = gesture.location(in: host.view)
        let size = CGSize(width: scrollView.bounds.width / scale, height: scrollView.bounds.height / scale)
        let rect = CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height)
        scrollView.zoom(to: rect, animated: true)
    }
}
