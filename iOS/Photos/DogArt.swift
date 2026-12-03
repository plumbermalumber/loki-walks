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
    @State private var slide: CGFloat = 0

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
                    .offset(x: slide, y: lift)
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

    /// Twelve moves, picked at random (never the same twice in a row), with a short random rest between.
    private func perform() async {
        var previous = -1
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(Double.random(in: 1.8...3.4)))
            guard !Task.isCancelled else { return }
            var move = Int.random(in: 0..<12)
            if move == previous { move = (move + 1) % 12 }
            previous = move
            switch move {
            case 0: // Hop
                await step(0.12, .easeOut) { stretchY = 0.9; stretchX = 1.08 }
                await step(0.25, .snappy) { lift = -26; stretchY = 1.08; stretchX = 0.95 }
                await step(0.25, .easeIn) { lift = 0; stretchY = 0.92; stretchX = 1.08 }
                await step(0.35, .bouncy) { stretchY = 1; stretchX = 1 }
            case 1: // Head tilt, the "huh?" look
                await step(0.35, .snappy) { tilt = -12 }
                try? await Task.sleep(for: .seconds(0.5))
                await step(0.35, .snappy) { tilt = 8 }
                await step(0.4, .bouncy) { tilt = 0 }
            case 2: // Tail-end wiggle
                for i in 0..<6 { await step(0.08, .linear) { tilt = i.isMultiple(of: 2) ? 6 : -6 } }
                await step(0.25, .bouncy) { tilt = 0 }
            case 3: // Spin hop
                await step(0.3, .snappy) { lift = -30; turn = 180 }
                await step(0.3, .easeIn) { lift = 0; turn = 360 }
                turn = 0
                await step(0.25, .bouncy) { stretchY = 1 }
            case 4: // Curious lean
                await step(0.4, .snappy) { stretchX = 1.1; stretchY = 1.1; lift = -6 }
                try? await Task.sleep(for: .seconds(0.3))
                await step(0.4, .bouncy) { stretchX = 1; stretchY = 1; lift = 0 }
            case 5: // Double hop
                for _ in 0..<2 {
                    await step(0.16, .snappy) { lift = -16; stretchY = 1.05 }
                    await step(0.16, .easeIn) { lift = 0; stretchY = 0.94 }
                }
                await step(0.3, .bouncy) { stretchY = 1 }
            case 6: // Zoomies: dash left, dash right, back home
                await step(0.22, .snappy) { slide = -28; tilt = -6 }
                await step(0.3, .snappy) { slide = 28; tilt = 6 }
                await step(0.35, .bouncy) { slide = 0; tilt = 0 }
            case 7: // Play bow
                await step(0.3, .snappy) { stretchY = 0.82; stretchX = 1.12; tilt = -5 }
                try? await Task.sleep(for: .seconds(0.45))
                await step(0.35, .bouncy) { stretchY = 1; stretchX = 1; tilt = 0 }
            case 8: // Shake off, like after a bath
                await step(0.1, .easeOut) { lift = -4 }
                for i in 0..<8 { await step(0.05, .linear) { tilt = i.isMultiple(of: 2) ? 9 : -9; stretchX = i.isMultiple(of: 2) ? 1.04 : 0.97 } }
                await step(0.3, .bouncy) { tilt = 0; stretchX = 1; lift = 0 }
            case 9: // Sniff the ground
                for _ in 0..<3 {
                    await step(0.12, .snappy) { stretchY = 0.95; tilt = 3 }
                    await step(0.12, .snappy) { stretchY = 1; tilt = 0 }
                }
            case 10: // Look around: left, right, front
                await step(0.35, .snappy) { turn = -35 }
                try? await Task.sleep(for: .seconds(0.3))
                await step(0.45, .snappy) { turn = 35 }
                try? await Task.sleep(for: .seconds(0.3))
                await step(0.4, .bouncy) { turn = 0 }
            default: // Big proud stretch
                await step(0.5, .easeOut) { stretchY = 1.14; stretchX = 0.94; lift = -4 }
                try? await Task.sleep(for: .seconds(0.35))
                await step(0.4, .bouncy) { stretchY = 1; stretchX = 1; lift = 0 }
            }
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
