#if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
import SwiftUI
#if canImport(ImagePlayground)
import ImagePlayground
#endif

/// Hold the selected pictures only while the reader is open. The unchanged
/// manuscript remains available for restoring an illustration at any point.
@MainActor struct JourneyReaderArtPreview: View {
    let leaf: JourneyReaderBook.Leaf
    let previous: CGImage?
    let onAccept: (CGImage?) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var task: Task<Void,Never>?
    @State private var ticket = UUID()
    @State private var candidate: CGImage?
    @State private var issue: String?
    @State private var look = "Illustration"

    var body: some View {
        VStack(spacing:8) {
            HStack {
                Text("Page art").font(.headline)
                Spacer()
                Button("Close") {dismiss()}.frame(minHeight:44)
            }.padding(.horizontal,18)
            ScrollView {
                VStack(spacing:14) {
                    if let image=candidate ?? previous {
                        Image(decorative:image,scale:1).resizable().scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius:18))
                    } else {
                        JourneyReaderPicture(leaf:leaf,png:nil)
                    }
                    Text(verbatim:leaf.step.text).font(.body)
                    if let candidate {
                        Text("Does this picture fit the story? Check it before showing your child.").font(.subheadline)
                        Button("Use this picture") {
                            guard phase == .active else {return}
                            onAccept(candidate)
                            dismiss()
                        }.buttonStyle(.borderedProminent)
                        Button("Discard picture") {self.candidate=nil}.frame(minHeight:44)
                    } else if task != nil {
                        ProgressView("Drawing a new illustration…")
                        Button("Cancel",action:cancel).frame(minHeight:44)
                    } else {
                        #if canImport(ImagePlayground)
                        if #available(iOS 18.4,macOS 15.4,*) {
                            Picker("Picture style",selection:$look) {
                                ForEach(["Illustration","Clay","Sketch"],id:\.self) { Text($0) }
                            }.pickerStyle(.segmented)
                            Button {make()} label: {
                                Label("Make a new picture",systemImage:"sparkles").frame(minHeight:40)
                            }.buttonStyle(.borderedProminent)
                        }
                        #endif
                        if previous != nil {
                            Button("Restore original art") {onAccept(nil);dismiss()}.frame(minHeight:44)
                        }
                    }
                    if let issue {Text(issue).font(.callout).foregroundColor(.secondary)}
                    Text("Image Playground uses the original scene and story word on supported devices. Your drawing stays separate. Page art lasts until you close the book. Save the PDF to keep it.")
                        .font(.footnote).foregroundColor(.secondary)
                }.frame(maxWidth:490).frame(maxWidth:.infinity).padding(18)
            }
        }
        .privacySensitive()
        .onChange(of:phase) { if $0 != .active {cancel();candidate=nil} }
        .onDisappear {cancel()}
        #if os(macOS)
        .frame(minWidth:440,idealWidth:560,minHeight:490,idealHeight:710)
        #endif
    }

    private func cancel() {
        ticket=UUID()
        task?.cancel()
        task=nil
    }

    #if canImport(ImagePlayground)
    @available(iOS 18.4,macOS 15.4,*)
    private func make() {
        guard task==nil,phase == .active else {return}
        let id=UUID(), style:ImagePlaygroundStyle=look=="Sketch" ? .sketch:look=="Clay" ? .animation:.illustration
        ticket=id
        issue=nil
        task=Task { @MainActor in
            defer {if id==ticket {task=nil}}
            do {
                let creator=try await ImageCreator()
                try Task.checkCancellation()
                // Never pass the adult idea, caption, private artwork,
                // identity, account data or any external provider style.
                guard creator.availableStyles.contains(style),
                      let scene=JourneyReaderPDF.picture(leaf,png:nil) else {throw JourneyReaderPDF.Problem.picture}
                let prompt="A warm picture book scene with a \(leaf.step.word). Keep the pictured characters and colors. No lettering."
                for try await result in creator.images(for:[.image(scene),.text(prompt)],style:style,limit:1) {
                    try Task.checkCancellation()
                    guard ticket==id,phase == .active else {return}
                    let image=result.cgImage
                    guard image.width>0,image.height>0,image.width<=2048,image.height<=2048 else {throw JourneyReaderPDF.Problem.picture}
                    candidate=image
                    return
                }
                throw JourneyReaderPDF.Problem.picture
            } catch {
                if id==ticket && !Task.isCancelled {
                    issue="Couldn’t make this picture. Check Image Playground availability or try another style. Your original page is safe."
                }
            }
        }
    }
    #endif
}
#endif
