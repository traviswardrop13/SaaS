#if (DEBUG || SONA_STUDIO) && canImport(UIKit)
import SwiftUI
import PDFKit
import UniformTypeIdentifiers

/// Entry point for the unlocked adult editor. A choice only opens a local
/// preview. The adult must choose Print or a Files destination separately.
@MainActor struct StudioIllustrationPrint: View {
    let activity: StudioActivity
    @StateObject private var selection = Selection()

    private final class Selection: ObservableObject {
        @Published var format: StudioIllustrationDocument.Format?
    }

    var body: some View {
        Menu {
            if activity.kind == "book" {
                Button { selection.format = .story } label: {
                    Label(activity.fork == nil ? "Illustrated story" : "Story with both endings", systemImage: "book")
                }
            }
            Button { selection.format = .games } label: {
                Label("Paper games and cards", systemImage: "square.on.square")
            }
            Button { selection.format = .coloring } label: {
                Label("Coloring pages", systemImage: "paintbrush")
            }
        } label: {
            Label("Print or save PDF", systemImage: "printer")
                .font(.subheadline.bold()).frame(minHeight: 44)
        }
        .disabled(!activity.isValid)
        .accessibilityHint("Preview the pages first.")
        .sheet(item: $selection.format) { format in
            StudioPrintPreview(activity: activity, format: format)
        }
    }
}

@MainActor private struct StudioPrintPreview: View {
    let activity: StudioActivity
    let format: StudioIllustrationDocument.Format
    @Environment(\.dismiss) private var dismiss
    @StateObject private var preview = Preview()

    private final class Preview: ObservableObject {
        @Published var file: File?
        @Published var saving = false
        @Published var failure: String?
    }

    private struct File: FileDocument {
        static var readableContentTypes: [UTType] { [.pdf] }
        let bytes: Data
        init(_ bytes: Data) { self.bytes = bytes }
        init(configuration: ReadConfiguration) throws {
            guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
            bytes = data
        }
        func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
            FileWrapper(regularFileWithContents: bytes)
        }
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                if let file = preview.file {
                    Pages(bytes: file.bytes)
                    Divider()
                    HStack(spacing: 18) {
                        PrintButton(file: file, title: "Sona \(format.rawValue)", monochrome: format == .coloring) {
                            preview.failure = "Couldn’t print these pages. You can save the PDF and try again."
                        }
                        .frame(minHeight: 44).fixedSize()
                        Spacer()
                        Button { preview.saving = true } label: {
                            Label("Save PDF", systemImage: "square.and.arrow.down")
                                .font(.headline).frame(minHeight: 44)
                        }
                    }
                    .padding(.horizontal, 24).padding(.vertical, 6)
                } else if preview.failure == nil {
                    ProgressView("Drawing your pages…")
                }
                if let message = preview.failure {
                    Text(message).font(.callout).padding(16)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .navigationTitle(format.rawValue)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
            }
        }
        .navigationViewStyle(.stack)
        .task {
            guard preview.file == nil else { return }
            let activity = activity, format = format
            let draw = Task.detached(priority: .userInitiated) {
                StudioIllustrationDocument.make(activity, format: format)
            }
            let result = await withTaskCancellationHandler(operation: { await draw.value }, onCancel: { draw.cancel() })
            guard !Task.isCancelled else { return }
            if let result, PDFDocument(data: result) != nil { preview.file = File(result) }
            else { preview.failure = "Couldn’t open these pages. Close the preview and try again." }
        }
        .fileExporter(isPresented: $preview.saving, document: preview.file, contentType: .pdf,
                      defaultFilename: "Sona \(format.rawValue)") { result in
            switch result {
            case .success: preview.failure = nil
            case .failure(let error) where (error as? CocoaError)?.code == .userCancelled: break
            case .failure: preview.failure = "Couldn’t save these pages. Please try another location."
            }
        }
    }

    private struct Pages: UIViewRepresentable {
        let bytes: Data
        func makeUIView(context: Context) -> PDFView {
            let view = PDFView()
            view.displayMode = .singlePageContinuous
            view.displayDirection = .vertical
            view.autoScales = true
            view.document = PDFDocument(data: bytes)
            return view
        }
        func updateUIView(_ view: PDFView, context: Context) {}
    }

    private struct PrintButton: UIViewRepresentable {
        let file: File
        let title: String
        let monochrome: Bool
        let onError: () -> Void

        func makeUIView(context: Context) -> UIButton {
            var configuration = UIButton.Configuration.plain()
            configuration.image = UIImage(systemName: "printer")
            configuration.imagePadding = 7
            configuration.title = "Print"
            return UIButton(configuration: configuration, primaryAction: UIAction { action in
                guard let source = action.sender as? UIView,
                      UIPrintInteractionController.isPrintingAvailable,
                      UIPrintInteractionController.canPrint(file.bytes) else { onError(); return }
                let printUI = UIPrintInteractionController.shared
                let details = UIPrintInfo(dictionary: nil)
                details.jobName = title
                details.outputType = monochrome ? .grayscale : .general
                printUI.printInfo = details
                printUI.printingItem = file.bytes
                let finished: UIPrintInteractionController.CompletionHandler = { controller, _, error in
                    controller.printingItem = nil
                    if error != nil { onError() }
                }
                let shown: Bool
                if source.traitCollection.userInterfaceIdiom == .pad {
                    shown = printUI.present(from: source.bounds, in: source, animated: true, completionHandler: finished)
                } else {
                    shown = printUI.present(animated: true, completionHandler: finished)
                }
                if !shown { printUI.printingItem = nil; onError() }
            })
        }
        func updateUIView(_ button: UIButton, context: Context) {}
    }
}
#endif
