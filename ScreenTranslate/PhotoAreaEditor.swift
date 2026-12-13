import SwiftUI
import UIKit

struct PhotoAreaEditor: View {
    @Environment(\.dismiss) private var dismiss
    let image: UIImage
    let onApply: (PhotoSelection) -> Void
    @State private var selection: PhotoSelection

    init(image: UIImage, selection: PhotoSelection, onApply: @escaping (PhotoSelection) -> Void) {
        self.image = image
        self.onApply = onApply
        _selection = State(initialValue: selection)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("Drag the corners to select the text to translate.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                GeometryReader { proxy in
                    let oriented = selection.orientedSize(image.size)
                    let scale = min(proxy.size.width / oriented.width, proxy.size.height / oriented.height)
                    let size = CGSize(width: oriented.width * scale, height: oriented.height * scale)
                    preview(size: size)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                HStack {
                    Button {
                        selection.rotateClockwise()
                    } label: {
                        Label("Rotate 90°", systemImage: "rotate.right")
                    }
                    Spacer()
                    Button("Reset Area") { selection.area = PhotoSelection.fullArea }
                }
                .buttonStyle(.bordered)
            }
            .padding()
            .navigationTitle("Translation Area")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Translate") {
                        onApply(selection)
                        dismiss()
                    }
                }
            }
        }
    }

    private func preview(size: CGSize) -> some View {
        let crop = selection.cropRect(in: size)
        let sourcePreviewSize = selection.orientedSize(size)
        return ZStack(alignment: .topLeading) {
            Image(uiImage: image)
                .resizable()
                .frame(width: sourcePreviewSize.width, height: sourcePreviewSize.height)
                .rotationEffect(.degrees(Double(selection.quarterTurns) * 90))
                .frame(width: size.width, height: size.height)
                .clipped()

            Path { path in
                path.addRect(CGRect(origin: .zero, size: size))
                path.addRect(crop)
            }
            .fill(.black.opacity(0.55), style: FillStyle(eoFill: true))
            .allowsHitTesting(false)
            Path { $0.addRect(crop) }
                .stroke(.white, lineWidth: 2)
                .allowsHitTesting(false)

            if size.width > 0, size.height > 0 {
                handle(at: CGPoint(x: crop.minX, y: crop.minY), in: size, leading: true)
                handle(at: CGPoint(x: crop.maxX, y: crop.maxY), in: size, leading: false)
            }
        }
        .frame(width: size.width, height: size.height)
        .coordinateSpace(name: "translation-area")
    }

    private func handle(at point: CGPoint, in size: CGSize, leading: Bool) -> some View {
        Circle()
            .fill(.white)
            .overlay { Circle().strokeBorder(.blue, lineWidth: 2) }
            .frame(width: 19, height: 19)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
            .accessibilityLabel(leading ? "Top left crop corner" : "Bottom right crop corner")
            .position(point)
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named("translation-area"))
                    .onChanged { value in
                        let point = CGPoint(x: value.location.x / size.width, y: value.location.y / size.height)
                        selection.moveCorner(to: point, leading: leading)
                    }
            )
    }
}

extension PhotoSelection {
    func render(_ image: UIImage) -> UIImage {
        guard self != PhotoSelection() else { return image }
        let oriented = orientedSize(image.size)
        let crop = cropRect(in: oriented)
        guard crop.width > 0, crop.height > 0 else { return image }
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        return UIGraphicsImageRenderer(size: crop.size, format: format).image { renderer in
            let context = renderer.cgContext
            context.translateBy(x: oriented.width / 2 - crop.minX, y: oriented.height / 2 - crop.minY)
            context.rotate(by: CGFloat(quarterTurns) * .pi / 2)
            image.draw(in: CGRect(
                x: -image.size.width / 2, y: -image.size.height / 2,
                width: image.size.width, height: image.size.height
            ))
        }
    }
}
