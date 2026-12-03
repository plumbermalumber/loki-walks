import SwiftUI
import SwiftData
import PhotosUI
import Vision
import VisionKit
import PDFKit
import UniformTypeIdentifiers

// MARK: Scanning and reading paper, all on this iPhone

/// Apple's document camera: finds the page edges, flattens and sharpens it.
struct DocumentScanner: UIViewControllerRepresentable {
    let onScan: ([UIImage]) -> Void
    @Environment(\.dismiss) private var dismiss

    static var isAvailable: Bool { VNDocumentCameraViewController.isSupported }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let camera = VNDocumentCameraViewController()
        camera.delegate = context.coordinator
        return camera
    }

    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let parent: DocumentScanner
        init(parent: DocumentScanner) { self.parent = parent }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            let pages = (0..<scan.pageCount).map { scan.imageOfPage(at: $0) }
            parent.onScan(pages)
            parent.dismiss()
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { parent.dismiss() }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) { parent.dismiss() }
    }
}

enum PaperReader {
    /// Reads the printed or handwritten words on a page, on this iPhone (Apple's Live Text engine).
    static func text(in images: [UIImage]) async -> String {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                var pages: [String] = []
                for image in images {
                    guard let cg = image.cgImage else { continue }
                    let request = VNRecognizeTextRequest()
                    request.recognitionLevel = .accurate
                    request.usesLanguageCorrection = true
                    try? VNImageRequestHandler(cgImage: cg, orientation: image.cgOrientation).perform([request])
                    let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
                    pages.append(lines.joined(separator: "\n"))
                }
                continuation.resume(returning: pages.joined(separator: "\n\n"))
            }
        }
    }

    /// Opens a PDF or a picture file. Returns page pictures (for the record) and the text.
    /// A PDF with real text is read directly; a scanned PDF is read like a photo.
    static func open(_ url: URL) async -> (pages: [UIImage], text: String) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        if UTType(filenameExtension: url.pathExtension)?.conforms(to: .pdf) == true, let pdf = PDFDocument(url: url) {
            let count = min(pdf.pageCount, 6)
            var images: [UIImage] = []
            var text = ""
            for index in 0..<count {
                guard let page = pdf.page(at: index) else { continue }
                text += (page.string ?? "") + "\n\n"
                let bounds = page.bounds(for: .mediaBox)
                let scale = 1400 / max(1, bounds.width)
                images.append(page.thumbnail(of: CGSize(width: bounds.width * scale, height: bounds.height * scale), for: .mediaBox))
            }
            if text.trimmingCharacters(in: .whitespacesAndNewlines).count < 40 {
                text = await Self.text(in: images)
            }
            return (images, text)
        }
        guard let data = try? Data(contentsOf: url), let image = UIImage(data: data) else { return ([], "") }
        return ([image], await Self.text(in: [image]))
    }

    /// Stacks several pages into one picture, small enough to sync quickly.
    static func combine(_ images: [UIImage], maxWidth: CGFloat = 1400) -> Data? {
        guard !images.isEmpty else { return nil }
        let width = min(maxWidth, images.map(\.size.width).max() ?? maxWidth)
        let sizes = images.map { CGSize(width: width, height: $0.size.height * width / max(1, $0.size.width)) }
        let total = CGSize(width: width, height: sizes.reduce(0) { $0 + $1.height })
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let stacked = UIGraphicsImageRenderer(size: total, format: format).image { _ in
            var y: CGFloat = 0
            for (image, size) in zip(images, sizes) {
                image.draw(in: CGRect(origin: CGPoint(x: 0, y: y), size: size))
                y += size.height
            }
        }
        return stacked.jpegData(compressionQuality: 0.7)
    }
}

private extension UIImage {
    var cgOrientation: CGImagePropertyOrientation {
        switch imageOrientation {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .upMirrored: return .upMirrored
        case .downMirrored: return .downMirrored
        case .leftMirrored: return .leftMirrored
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }
}

// MARK: Vet records

/// The vet records list on a dog's page.
struct VetRecordRows: View {
    let dog: Dog
    @Query(sort: \VetRecord.date, order: .reverse) private var all: [VetRecord]
    @Environment(\.modelContext) private var context
    @State private var adding = false

    var body: some View {
        let records = all.filter { $0.dogID == dog.id }
        ForEach(records) { record in
            SwipeDeleteRow {
                context.delete(record)
                DataController.shared.save()
            } content: {
            NavigationLink { VetRecordDetailView(record: record) } label: {
                HStack {
                    VetRecordRow(record: record)
                    Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            }
        }
        Button { adding = true } label: {
            Label("Add a vet record", systemImage: "plus.circle.fill").font(.subheadline.weight(.semibold))
        }
            .sheet(isPresented: $adding) { NavigationStack { VetRecordEditView(dog: dog, record: nil) } }
    }
}

struct VetRecordRow: View {
    let record: VetRecord

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let data = record.image, let image = UIImage(data: data) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Image(systemName: "doc.text.fill").font(.title3).foregroundStyle(Color.lokiMint)
                }
            }
            .frame(width: 40, height: 52)
            .background(Color.white.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(record.title.isEmpty ? "Vet visit" : record.title).font(.subheadline.weight(.semibold))
                Text(record.date.formatted(date: .abbreviated, time: .omitted)).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if record.readByAI {
                Image(systemName: "sparkles").font(.caption).foregroundStyle(Color.lokiLilac)
                    .accessibilityLabel("Read by on-device AI")
            }
        }
    }
}

struct VetRecordDetailView: View {
    let record: VetRecord
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var confirmDelete = false
    @State private var zoomed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(record.date.formatted(date: .long, time: .omitted)).font(.subheadline).foregroundStyle(.secondary)
                if let data = record.image, let image = UIImage(data: data) {
                    Button { zoomed = true } label: {
                        Image(uiImage: image).resizable().scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Photo of the paper. Tap to enlarge.")
                }
                if !record.notes.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Notes").font(.headline)
                            Spacer()
                            if record.readByAI { AIBadge() }
                        }
                        Text(record.notes).font(.subheadline).textSelection(.enabled)
                    }
                    .padding(16)
                    .glassCard()
                }
                Label("Kept on this iPhone and in your own iCloud. Not shared with anyone.", systemImage: "lock.fill")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(20)
        }
        .background(GlowBackground(colors: [.lokiMint, .lokiSky, .lokiLilac]))
        .navigationTitle(record.title.isEmpty ? "Vet visit" : record.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { editing = true } label: { Label("Edit", systemImage: "pencil") }
                    if let data = record.image, let image = UIImage(data: data) {
                        ShareLink(item: Image(uiImage: image), preview: SharePreview(record.title, image: Image(uiImage: image))) {
                            Label("Share photo", systemImage: "square.and.arrow.up")
                        }
                    }
                    Button(role: .destructive) { confirmDelete = true } label: { Label("Delete", systemImage: "trash") }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .sheet(isPresented: $editing) { NavigationStack { VetRecordEditView(dog: nil, record: record) } }
        .fullScreenCover(isPresented: $zoomed) {
            if let data = record.image, let image = UIImage(data: data) { ZoomImageView(image: image) }
        }
        .confirmationDialog("Delete this record?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                context.delete(record)
                DataController.shared.save()
                dismiss()
            }
        }
    }
}

/// Pinch to zoom a paper photo.
struct ZoomImageView: View {
    let image: UIImage
    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            ScrollView([.horizontal, .vertical]) {
                Image(uiImage: image).resizable().scaledToFit()
                    .frame(width: UIScreen.main.bounds.width * scale)
            }
            .gesture(MagnifyGesture().onChanged { scale = min(5, max(1, $0.magnification)) })
            Button { dismiss() } label: {
                Image(systemName: "xmark.circle.fill").font(.title).foregroundStyle(.white, .black.opacity(0.5))
            }
            .padding()
            .accessibilityLabel("Close")
        }
    }
}

/// Add or edit a vet record by hand: title, date, notes and a photo or scan.
struct VetRecordEditView: View {
    let dog: Dog?
    let record: VetRecord?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var title = ""
    @State private var date = Date.now
    @State private var notes = ""
    @State private var image: Data?
    @State private var photoItem: PhotosPickerItem?
    @State private var scanning = false
    @State private var loaded = false

    var body: some View {
        Form {
            Section {
                TextField("Title, like Yearly checkup", text: $title)
                DatePicker("Date", selection: $date, in: ...Date.now, displayedComponents: .date)
                TextField("Notes", text: $notes, axis: .vertical).lineLimit(3...10)
            }
            .glassRows()
            Section {
                if let image, let ui = UIImage(data: image) {
                    Image(uiImage: ui).resizable().scaledToFit().frame(maxHeight: 220)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    Button("Remove photo", role: .destructive) { withAnimation { self.image = nil } }
                }
                if DocumentScanner.isAvailable {
                    Button { scanning = true } label: { Label("Scan a paper", systemImage: "doc.viewfinder") }
                }
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label("Choose a photo", systemImage: "photo")
                }
            } header: {
                Text("Photo (optional)")
            } footer: {
                Text("Stays on this iPhone and in your own iCloud.")
            }
            .glassRows()
        }
        .scrollContentBackground(.hidden)
        .background(GlowBackground(colors: [.lokiMint, .lokiSky, .lokiLilac]))
        .navigationTitle(record == nil ? "New vet record" : "Edit record")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.fontWeight(.bold) }
        }
        .fullScreenCover(isPresented: $scanning) {
            DocumentScanner { pages in image = PaperReader.combine(pages) }.ignoresSafeArea()
        }
        .onChange(of: photoItem) { _, item in
            Task {
                if let data = try? await item?.loadTransferable(type: Data.self) {
                    image = DogEditView.shrink(data, maxSide: 1600)
                }
            }
        }
        .onAppear {
            guard !loaded, let record else { return }
            loaded = true
            title = record.title; date = record.date; notes = record.notes; image = record.image
        }
    }

    private func save() {
        if let record {
            record.title = title; record.date = date; record.notes = notes; record.image = image
        } else if let dog {
            context.insert(VetRecord(dogID: dog.id, date: date, title: title, notes: notes, image: image))
        }
        DataController.shared.save()
        dismiss()
    }
}
