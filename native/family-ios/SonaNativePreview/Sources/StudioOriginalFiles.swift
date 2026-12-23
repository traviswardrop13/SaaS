#if DEBUG && !SONA_STUDIO_SALES
import SwiftUI
import UniformTypeIdentifiers
import UIKit

private typealias Ink = StudioEditorInk

private struct OriginalJSONFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let bytes: Data
    init(_ data: Data) { bytes=data }
    init(configuration: ReadConfiguration) throws {
        guard let data=configuration.file.regularFileContents, data.count<StudioPortable.limit else {
            throw StudioPortable.Failure.size
        }
        bytes=data
    }
    func fileWrapper(configuration:WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents:bytes)
    }
}

/// Export only after the adult has inspected the prompt. Never read the clipboard
/// automatically. It can hold content that belongs to a different account.
struct StudioPromptHandoff: View {
    let request: StudioOriginalBrief
    @State private var checked=false
    @State private var copied=false
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            Label("Try your own AI",systemImage:"doc.on.doc").font(.headline)
            Text("Sona won’t send anything. You can copy the writing instructions, your idea, practice words and any draft above to another AI. Its terms and charges apply.")
            Text("Save any work first. Leaving the app clears unsaved edits. Return to Sona Studio → From scratch. Reopen your saved version for an edit, or choose the same settings for a new project. For a one-scene reply, select the same scene again. Paste the reply in Project files.")
                .font(.footnote).foregroundColor(Ink.muted)
            if let message=StudioOriginal.request(request) {
                DisclosureGroup("View the exact instructions") {
                    Text(verbatim:message.system + "\n\n" + message.prompt)
                        .font(.system(.footnote,design:.monospaced)).padding(.vertical,8)
                        .fixedSize(horizontal:false,vertical:true)
                }
            }
            Toggle("I’ve checked for personal information and saved my work.",isOn:$checked)
            Button {
                guard checked, let message=StudioOriginal.request(request) else { return }
                let text=message.system + "\n\n" + message.prompt
                UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier:text]],
                    options:[.localOnly:true,.expirationDate:Date().addingTimeInterval(300)])
                copied=true
            } label: {
                Text(copied ? "Copied for five minutes" : "Copy writing instructions")
            }.buttonStyle(StudioAction(fullWidth:true)).disabled(!checked)
                .accessibilityIdentifier("original-copy-request")
        }.padding(14).background(.white,in:RoundedRectangle(cornerRadius:18))
    }
}

/// Debug only. A preview document cannot sign in, create a transaction or
/// write directly to the shelf. A fresh import goes through the normal review.
@MainActor struct StudioOriginalFiles: View {
    @ObservedObject var project: StudioOriginalDocument
    let kind, sound: String
    let length: Int
    let privateLabel: String
    let session: UUID
    @State private var importing=false
    @State private var exporting=false
    @State private var file: OriginalJSONFile?
    @State private var pasting=false
    @State private var reply=""
    @State private var candidate: StudioActivity?
    @State private var report: String?
    @State private var success=false
    @FocusState private var typing:Bool

    private var context: StudioOriginalBrief {
        let prior = project.revisionIndex == nil ? nil : project.current.flatMap { StudioOriginal.manuscript($0) }
        return .init(kind:kind,sound:sound,length:length,idea:"Review this original project.",previous:prior,pageIndex:project.revisionIndex)
    }
    private func inspect(_ data:Data,fileImport:Bool=false) {
        guard session == project.tokenForReset, !project.busy else {return}
        success=false
        candidate=nil
        report=nil
        do {
            candidate=try StudioPortable.check(data,replyTo:fileImport ? nil : context,privateLabel:privateLabel)
            reply=""
            pasting=false
        } catch {report=error.localizedDescription}
    }
    private func read(_ result:Result<URL,Error>) {
        guard session == project.tokenForReset, !project.busy else {return}
        switch result {
        case .success(let url):
            let scoped=url.startAccessingSecurityScopedResource()
            defer { if scoped {url.stopAccessingSecurityScopedResource()} }
            do {
                guard try url.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile == true else {
                    throw StudioPortable.Failure.format
                }
                let handle=try FileHandle(forReadingFrom:url)
                defer { try? handle.close() }
                inspect(try handle.read(upToCount:StudioPortable.limit) ?? Data(),fileImport:true)
            } catch {report="Couldn’t read that project. Choose a downloaded JSON file."}
        case .failure(let error):
            if (error as? CocoaError)?.code != .userCancelled { report="Couldn’t open that file." }
        }
    }
    private func reset() {
        report=nil
        success=false
        candidate=nil
        reply=""
        pasting=false
        file=nil
        typing=false
    }
    var body: some View {
        DisclosureGroup {
            VStack(alignment:.leading,spacing:12) {
                Text("Bring a project from the Mac or browser workshop, or paste an AI reply. New drafts stay here until you’ve reviewed them.")
                    .font(.callout)
                Button {
                    reset()
                    importing=true
                } label: { Label("Open a project",systemImage:"folder") }
                    .frame(minHeight:44).accessibilityIdentifier("original-import")
                Button {
                    let show = !pasting
                    reset()
                    pasting=show
                } label: { Label(pasting ? "Cancel paste" : "Paste an AI reply",systemImage:"doc.on.clipboard") }
                    .frame(minHeight:44)
                if pasting {
                    Text(context.pageIndex.map { "Replace only \(context.label($0)). Paste the text and script for this scene." } ?? "For a plain reply, match the original settings above. A project includes its own settings.")
                        .font(.footnote).foregroundColor(Ink.muted)
                    TextEditor(text:$reply).font(.system(.caption,design:.monospaced))
                        .disableAutocorrection(true).textInputAutocapitalization(.never)
                        .frame(height:125).padding(6).overlay(RoundedRectangle(cornerRadius:12).stroke(Ink.line))
                        .focused($typing).accessibilityLabel("JSON reply")
                        .onChange(of:reply) { text in
                            if text.utf8.count>=StudioPortable.limit {
                                reply=""
                                report=StudioPortable.Failure.size.localizedDescription
                            }
                        }
                    Button("Check reply") {
                        typing=false
                        inspect(Data(reply.utf8))
                    }.buttonStyle(StudioAction(fullWidth:true)).disabled(reply.isEmpty)
                }
                if let item=candidate { preview(item) }
                if let item=project.current, candidate==nil, !pasting {
                    Divider()
                    Text(project.reviewed ? "Check for personal details before sharing. Project files include the activity and sound. They omit your idea, profile and practice history." : "Check every scene above to unlock export.")
                        .font(.footnote).foregroundColor(Ink.muted)
                    Button {
                        reset()
                        guard session == project.tokenForReset, project.reviewed, item == project.current else {return}
                        do {
                            file=OriginalJSONFile(try StudioPortable.encode(item,privateLabel:privateLabel))
                            exporting=true
                        } catch { report=error.localizedDescription }
                    } label: {Label("Export reviewed project",systemImage:"square.and.arrow.up")}
                        .frame(minHeight:44).disabled(!project.reviewed)
                        .accessibilityIdentifier("original-export")
                }
                if let text=report {
                    Label(text,systemImage:success ? "checkmark.circle" : "exclamationmark.circle")
                        .foregroundColor(success ? Ink.teal : Ink.error).font(.callout)
                }
            }.frame(maxWidth:.infinity,alignment:.leading).padding(.top,14)
        } label: { Label("Project files",systemImage:"folder.fill").font(.headline) }
            .padding(16).background(.white,in:RoundedRectangle(cornerRadius:18))
            .fileImporter(isPresented:$importing,allowedContentTypes:[.json],onCompletion:read)
            .fileExporter(isPresented:$exporting,document:file,contentType:.json,defaultFilename:"Sona Project") { result in
                guard session == project.tokenForReset else { return }
                file=nil
                if case .success = result {success=true; report="Project exported."}
                if case .failure(let error) = result, (error as? CocoaError)?.code != .userCancelled { report="Couldn’t save that file." }
            }
            .onChange(of:project.current?.id) { _ in reset() }
            .onChange(of:context) { _ in candidate=nil; report=nil }
    }

    private func preview(_ item:StudioActivity) -> some View {
        VStack(alignment:.leading,spacing:10) {
            if let source=item.steps.first?.script {
                StudioScriptPoster(source:source,book:item.kind=="book")
                    .aspectRatio(1.4,contentMode:.fit).clipShape(RoundedRectangle(cornerRadius:14))
            }
            Text(verbatim:item.title).font(.headline)
            Text("\(item.sound) sound · \(item.steps.count) \(item.kind=="book" ? "pages per path" : "rounds")").font(.callout)
            Text("Opening this draft clears the idea field and restarts review. Check the content before sharing it with a child.")
                .font(.footnote).foregroundColor(Ink.muted)
            Button("Open for review") {
                guard session == project.tokenForReset, !project.busy, candidate==item else {return}
                reset()
                project.open(item,source:.manual)
            }.buttonStyle(StudioAction(fullWidth:true)).accessibilityIdentifier("original-open-reviewed")
            Button("Discard import") {reset()}.frame(minHeight:44)
        }
    }
}
#endif
