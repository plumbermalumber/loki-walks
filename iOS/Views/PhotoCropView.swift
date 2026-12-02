import SwiftUI

/// Move and zoom a photo inside a circle, then keep just that part.
struct PhotoCropView: View {
    let image: UIImage
    var onDone: (Data) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    private let side: CGFloat = 300

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                photo
                    .gesture(
                        SimultaneousGesture(
                            MagnificationGesture()
                                .onChanged { value in scale = max(1, min(lastScale * value, 6)) }
                                .onEnded { _ in lastScale = scale },
                            DragGesture()
                                .onChanged { value in
                                    offset = CGSize(width: lastOffset.width + value.translation.width,
                                                    height: lastOffset.height + value.translation.height)
                                }
                                .onEnded { _ in lastOffset = offset }
                        )
                    )
                // Dim everything outside the circle.
                CircleHole(diameter: side)
                    .fill(Color.black.opacity(0.6), style: FillStyle(eoFill: true))
                    .allowsHitTesting(false)
                    .ignoresSafeArea()
                Circle()
                    .strokeBorder(.white.opacity(0.9), lineWidth: 2)
                    .frame(width: side, height: side)
                    .allowsHitTesting(false)
                VStack {
                    Spacer()
                    Text("Drag to move, pinch to zoom")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.8))
                        .padding(.bottom, 24)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Choose", action: crop).fontWeight(.bold) }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .preferredColorScheme(.dark)
    }

    private var photo: some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFill()
            .frame(width: side, height: side)
            .scaleEffect(scale)
            .offset(offset)
            .frame(width: side, height: side)
    }

    /// Renders exactly what's inside the circle as a square photo.
    @MainActor
    private func crop() {
        let renderer = ImageRenderer(content: photo.clipped())
        renderer.scale = 3
        if let cropped = renderer.uiImage, let data = cropped.jpegData(compressionQuality: 0.85) {
            onDone(data)
        }
        dismiss()
    }
}

/// A full-screen rectangle with a round hole in the middle.
private struct CircleHole: Shape {
    let diameter: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path(rect)
        path.addEllipse(in: CGRect(x: rect.midX - diameter / 2, y: rect.midY - diameter / 2,
                                   width: diameter, height: diameter))
        return path
    }
}

/// Wraps a photo waiting to be cropped, so it can drive a sheet.
struct CropTarget: Identifiable {
    let id = UUID()
    let image: UIImage
}
