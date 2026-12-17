#if (DEBUG || SONA_STUDIO) && canImport(UIKit)
import SwiftUI
#if canImport(ImagePlayground)
import ImagePlayground
#endif

/// Local image variations for an adult's saved book. Never edit a shared
/// activity or its receipt. The player reads only the chosen JPEG sidecar.
@MainActor struct StudioPrivateArt: View {
    let activity: StudioActivity
    let canCreate: Bool
    let load: @MainActor (StudioActivity, Int) -> Data?
    let save: @MainActor (Data?, StudioActivity, Int) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var page = 0
    @State private var right = false
    @State private var draft: Data?
    @State private var saved: Data?
    @State private var request: Task<Void,Never>?
    @State private var job = UUID()
    @State private var issue: String?
    @State private var look = "illustration"

    private var index: Int { right && page >= 2 ? page + 4 : page }
    private var book: StudioActivity { activity.reading(alternate:right) }
    private var step: StudioStep { book.steps[page] }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment:.leading,spacing:16) {
                    if let fork = activity.fork {
                        Menu {
                            Button(fork.left) { right = false; page = 2 }
                            Button(fork.right) { right = true; page = 2 }
                        } label: {
                            Label(right ? fork.right : fork.left,systemImage:"arrow.triangle.branch")
                                .frame(minHeight:44)
                        }
                    }
                    HStack {
                        Button { page = max(0,page - 1) } label: {
                            Image(systemName:"arrow.left").frame(width:44,height:44)
                        }.disabled(page == 0).accessibilityLabel("Previous page")
                        Spacer()
                        Text("Page \(page+1) of \(book.steps.count)").font(.headline)
                        Spacer()
                        Button { page = min(book.steps.count-1,page+1) } label: {
                            Image(systemName:"arrow.right").frame(width:44,height:44)
                        }.disabled(page+1 == book.steps.count).accessibilityLabel("Next page")
                    }
                    Group {
                        if let data = draft ?? saved, let image = UIImage(data:data) {
                            Image(uiImage:image).resizable().scaledToFit().accessibilityLabel(step.word)
                        } else { StudioIllustration(activity:book,index:page) }
                    }.frame(maxWidth:.infinity).frame(height:280)
                        .clipShape(RoundedRectangle(cornerRadius:24))
                    Text(step.text).font(.system(.title3,design:.rounded).weight(.semibold))
                    if draft != nil {
                        Text("Check the picture before your child sees it. Does it match this page?")
                        Button("Use this picture") { commit(draft) }
                            .buttonStyle(EchoAction.Style()).disabled(!canCreate || request != nil)
                        Button("Discard picture") { draft = nil }
                    } else if saved != nil {
                        Label("Saved on this device",systemImage:"checkmark.circle.fill").font(.subheadline.bold())
                        Button("Restore original illustration") { commit(nil) }
                    }
                    if let issue { Text(issue).font(.callout).foregroundStyle(StudioEditorInk.error) }
                    if request != nil {
                        ProgressView("Making an illustration…")
                        Button("Cancel",action:cancel)
                    } else if canCreate {
                        #if canImport(ImagePlayground)
                        if #available(iOS 18.4,*) {
                            Picker("Art style",selection:$look) {
                                Text("Illustration").tag("illustration")
                                Text("Clay").tag("animation")
                                Text("Sketch").tag("sketch")
                            }.pickerStyle(.segmented)
                            Button { produce() } label: {
                                Label(draft == nil ? "Make a picture" : "Try another", systemImage:"sparkles")
                                    .frame(maxWidth:.infinity,minHeight:44)
                            }.buttonStyle(EchoAction.Style())
                            Text("Uses the animal, setting and practice word on supported devices. Only pictures you approve appear in the book. Printouts keep the original illustrations.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        #endif
                    }
                }
                .padding(20).frame(maxWidth:600).frame(maxWidth:.infinity)
            }
            .navigationTitle("Book illustrations").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement:.confirmationAction) { Button("Done") { dismiss() } } }
            .background(StudioEditorInk.paper.ignoresSafeArea())
        }
        .navigationViewStyle(.stack).tint(StudioEditorInk.teal)
        .onAppear { reload() }
        .onChange(of:index) { _ in reload() }
        .onChange(of:phase) { if $0 != .active { cancel(); draft = nil } }
        .onDisappear { cancel() }
        .privacySensitive()
    }

    private func cancel() { job = UUID(); request?.cancel(); request = nil }
    private func reload() { cancel(); issue = nil; draft = nil; saved = load(activity,index) }
    private func commit(_ data:Data?) {
        guard phase == .active, request == nil, data == nil || canCreate else { return }
        do { try save(data,activity,index); reload() }
        catch { issue = error.localizedDescription }
    }

    #if canImport(ImagePlayground)
    @available(iOS 18.4,*)
    private func produce() {
        guard canCreate, activity.isValid, request == nil, phase == .active else { return }
        let id = UUID(), input = step, target = index
        job = id; issue = nil
        request = Task { @MainActor in
            defer { if id == job { request = nil } }
            do {
                let creator = try await ImageCreator()
                try Task.checkCancellation()
                let style:ImagePlaygroundStyle = look == "sketch" ? .sketch : look == "animation" ? .animation : .illustration
                guard creator.availableStyles.contains(style) else { throw StudioFailure.unavailable }
                let pose = ["rest":"looking around","cheer":"celebrating","run":"running","peek":"peeking","sit":"sitting"][input.scene?.pose ?? ""] ?? "smiling"
                // Only validated catalog tokens. No caption, prompt, identifier, family name or photo.
                let prompt = "Whimsical original children's book illustration, a small friendly \(book.buddy) \(pose) next to a \(input.word), \(input.world) setting, \(input.scene?.weather ?? "clear") sky. Bright playful colors, no writing."
                for try await result in creator.images(for:[.text(prompt)],style:style,limit:1) {
                    try Task.checkCancellation()
                    guard id == job, index == target, phase == .active else { return }
                    let size = CGSize(width:768,height:768)
                    let format = UIGraphicsImageRendererFormat()
                    format.scale = 1; format.opaque = true
                    let image = UIGraphicsImageRenderer(size:size,format:format).image { _ in
                        let source = UIImage(cgImage:result.cgImage)
                        let scale = max(768/source.size.width,768/source.size.height)
                        let w = scale*source.size.width, h = scale*source.size.height
                        source.draw(in:CGRect(x:(768-w)/2,y:(768-h)/2,width:w,height:h))
                    }
                    for quality:CGFloat in [0.88,0.72,0.54,0.36] {
                        if let data = image.jpegData(compressionQuality:quality), data.count <= 256*1024 {
                            draft = data
                            return
                        }
                    }
                }
                throw StudioFailure.unavailable
            } catch {
                if job == id && !Task.isCancelled {
                    issue = "This picture couldn’t be made here. Check Image Playground availability or try a different style. The original page is safe."
                }
            }
        }
    }
    #endif
}
#endif
