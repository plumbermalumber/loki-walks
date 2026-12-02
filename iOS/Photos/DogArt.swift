import SwiftUI
import UIKit
import Vision
import CoreImage

/// Lifts the dog out of its photo, like touch and hold in Apple's Photos app.
/// It runs on this iPhone with Apple's built-in subject lifting. Nothing is uploaded,
/// and nothing is generated: it's the real photo, just cut out so it can move.
@MainActor
@Observable
final class DogArt {
    static let shared = DogArt()
    /// Settings switch: "Animate dog photos".
    static let animateKey = "animatePhotos"

    /// Bumped when a new cut-out is ready, so the pages showing it redraw.
    private(set) var version = 0
    @ObservationIgnored private var cutouts: [String: UIImage] = [:]
    @ObservationIgnored private var working: Set<String> = []
    @ObservationIgnored private var failed: Set<String> = []

    private static var folder: URL {
        let url = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("DogCutouts")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func key(id: UUID, photo: Data) -> String { "\(id.uuidString)-\(photo.count)" }

    /// The cut-out dog, or nil while it's being made (or if no dog was found in the photo).
    func cutout(id: UUID, photo: Data?) -> UIImage? {
        _ = version
        guard let photo else { return nil }
        let key = Self.key(id: id, photo: photo)
        if let image = cutouts[key] { return image }
        guard !working.contains(key), !failed.contains(key) else { return nil }
        let file = Self.folder.appendingPathComponent(key + ".png")
        if let data = try? Data(contentsOf: file), let image = UIImage(data: data) {
            cutouts[key] = image
            return image
        }
        working.insert(key)
        Task.detached(priority: .utility) {
            let image = Self.lift(photo)
            if let image, let png = image.pngData() { try? png.write(to: file) }
            await MainActor.run {
                self.working.remove(key)
                if let image { self.cutouts[key] = image; self.version += 1 } else { self.failed.insert(key) }
            }
        }
        return nil
    }

    func cutout(for dog: Dog) -> UIImage? { cutout(id: dog.id, photo: dog.photo) }

    private nonisolated static func lift(_ data: Data) -> UIImage? {
        guard let source = UIImage(data: data), let cg = source.cgImage else { return nil }
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: cg, options: [:])
        do {
            try handler.perform([request])
            guard let result = request.results?.first, !result.allInstances.isEmpty else { return nil }
            let buffer = try result.generateMaskedImage(ofInstances: result.allInstances, from: handler,
                                                        croppedToInstancesExtent: true)
            var image = CIImage(cvPixelBuffer: buffer)
            // Keep it small: it's shown at badge and header sizes.
            let longest = max(image.extent.width, image.extent.height)
            if longest > 600 {
                let scale = 600 / longest
                image = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            }
            guard let out = CIContext().createCGImage(image, from: image.extent) else { return nil }
            return UIImage(cgImage: out)
        } catch {
            return nil
        }
    }
}

/// The dog's photo at the top of their profile. With "Animate dog photos" on, the dog is lifted
/// out of the photo and does a little routine every few seconds: hops, head tilts, wiggles, spins.
struct DogPhotoStage: View {
    let id: UUID
    let photo: Data?
    var size: CGFloat = 150
    var fallback: AnyView

    @AppStorage(DogArt.animateKey) private var animate = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var art = DogArt.shared
    @State private var lift: CGFloat = 0
    @State private var tilt: Double = 0
    @State private var turn: Double = 0
    @State private var stretchX: CGFloat = 1
    @State private var stretchY: CGFloat = 1

    var body: some View {
        if animate, !reduceMotion, let cutout = art.cutout(id: id, photo: photo) {
            ZStack(alignment: .bottom) {
                Ellipse()
                    .fill(.black.opacity(0.35))
                    .frame(width: size * 0.6 * (1 + lift / 120), height: size * 0.09)
                    .blur(radius: 6)
                Image(uiImage: cutout)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size, height: size)
                    .scaleEffect(x: stretchX, y: stretchY, anchor: .bottom)
                    .rotationEffect(.degrees(tilt), anchor: .bottom)
                    .rotation3DEffect(.degrees(turn), axis: (x: 0, y: 1, z: 0))
                    .offset(y: lift)
                    .padding(.bottom, size * 0.04)
            }
            .frame(width: size * 1.2, height: size * 1.1)
            .task { await perform() }
            .transition(.scale.combined(with: .opacity))
            .accessibilityLabel("Animated photo of your dog")
        } else {
            fallback
        }
    }

    /// Five moves, taken in turn while the page is open: hop, head tilt, wiggle, spin hop, curious lean.
    private func perform() async {
        var move = 0
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(2.6))
            guard !Task.isCancelled else { return }
            switch move % 5 {
            case 0:
                await step(0.12, .easeOut) { stretchY = 0.9; stretchX = 1.08 }
                await step(0.25, .snappy) { lift = -26; stretchY = 1.08; stretchX = 0.95 }
                await step(0.25, .easeIn) { lift = 0; stretchY = 0.92; stretchX = 1.08 }
                await step(0.35, .bouncy) { stretchY = 1; stretchX = 1 }
            case 1:
                await step(0.35, .snappy) { tilt = -12 }
                try? await Task.sleep(for: .seconds(0.5))
                await step(0.35, .snappy) { tilt = 8 }
                await step(0.4, .bouncy) { tilt = 0 }
            case 2:
                for i in 0..<6 { await step(0.08, .linear) { tilt = i.isMultiple(of: 2) ? 6 : -6 } }
                await step(0.25, .bouncy) { tilt = 0 }
            case 3:
                await step(0.3, .snappy) { lift = -30; turn = 180 }
                await step(0.3, .easeIn) { lift = 0; turn = 360 }
                turn = 0
                await step(0.25, .bouncy) { stretchY = 1 }
            default:
                await step(0.4, .snappy) { stretchX = 1.1; stretchY = 1.1; lift = -6 }
                try? await Task.sleep(for: .seconds(0.3))
                await step(0.4, .bouncy) { stretchX = 1; stretchY = 1; lift = 0 }
            }
            move += 1
        }
    }

    private enum Curve { case easeOut, easeIn, linear, snappy, bouncy }

    @MainActor
    private func step(_ seconds: Double, _ curve: Curve, _ change: () -> Void) async {
        let animation: Animation
        switch curve {
        case .easeOut: animation = .easeOut(duration: seconds)
        case .easeIn: animation = .easeIn(duration: seconds)
        case .linear: animation = .linear(duration: seconds)
        case .snappy: animation = .snappy(duration: seconds)
        case .bouncy: animation = .bouncy(duration: seconds)
        }
        withAnimation(animation, change)
        try? await Task.sleep(for: .seconds(seconds))
    }
}
