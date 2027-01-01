import SwiftUI

/// Lets the person drag, pinch-zoom and twist-rotate their photo inside a 512×512
/// square before it's sent to Rust for final validation/encoding.
struct CropEditor: View {
    let source: UIImage
    let onDone: (Data) -> Void
    let onCancel: () -> Void

    @State private var offset: CGSize = .zero
    @State private var dragStart: CGSize = .zero
    @State private var scale: CGFloat = 1
    @State private var pinchStart: CGFloat = 1
    @State private var rotation: Angle = .zero
    @State private var rotateStart: Angle = .zero

    private let viewport: CGFloat = 300

    /// Scale that fully covers the square viewport, plus a small safety margin so
    /// rotating near 45° doesn't reveal a corner of white background.
    private var baseScale: CGFloat {
        max(viewport / source.size.width, viewport / source.size.height) * 1.15
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 22) {
                Text(t("Chỉnh ảnh", "Adjust photo"))
                    .font(.headline).foregroundStyle(.white).padding(.top, 20)

                ZStack {
                    Image(uiImage: source)
                        .resizable()
                        .frame(width: source.size.width * baseScale * scale,
                               height: source.size.height * baseScale * scale)
                        .rotationEffect(rotation)
                        .offset(offset)
                }
                .frame(width: viewport, height: viewport)
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .contentShape(Rectangle())
                .gesture(
                    DragGesture()
                        .onChanged { value in
                            offset = CGSize(width: dragStart.width + value.translation.width,
                                             height: dragStart.height + value.translation.height)
                        }
                        .onEnded { _ in dragStart = offset }
                )
                .gesture(
                    MagnificationGesture()
                        .onChanged { value in scale = max(1, min(4, pinchStart * value)) }
                        .onEnded { _ in pinchStart = scale }
                )
                .gesture(
                    RotationGesture()
                        .onChanged { value in rotation = rotateStart + value }
                        .onEnded { _ in rotateStart = rotation }
                )
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(sky, lineWidth: 3))
                .shadow(color: sky.opacity(0.4), radius: 20)

                Text(t("Kéo để di chuyển · Chụm để phóng to · Xoay bằng 2 ngón",
                       "Drag to move · Pinch to zoom · Twist with two fingers"))
                    .font(.caption).foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center).padding(.horizontal, 30)

                Spacer()

                HStack(spacing: 14) {
                    Button(t("Huỷ", "Cancel")) { beep(); onCancel() }
                        .font(.headline).foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 50).background(.white.opacity(0.15), in: Capsule())
                    Button(t("Đặt lại", "Reset")) {
                        beep()
                        withAnimation(.spring()) {
                            offset = .zero; dragStart = .zero
                            scale = 1; pinchStart = 1
                            rotation = .zero; rotateStart = .zero
                        }
                    }
                    .font(.headline).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 50).background(.white.opacity(0.15), in: Capsule())
                }
                Button(t("Xong", "Done")) {
                    beep()
                    if let data = render() { onDone(data) }
                }
                .buttonStyle(MainButton())
            }
            .padding(24)
        }
    }

    /// Renders exactly what's inside the viewport frame above onto a 512×512 canvas.
    private func render() -> Data? {
        let side: CGFloat = 512
        let k = side / viewport
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).pngData { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: side, height: side))
            let cg = ctx.cgContext
            cg.translateBy(x: side / 2 + offset.width * k, y: side / 2 + offset.height * k)
            cg.rotate(by: rotation.radians)
            let w = source.size.width * baseScale * scale * k
            let h = source.size.height * baseScale * scale * k
            source.draw(in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
        }
    }
}
