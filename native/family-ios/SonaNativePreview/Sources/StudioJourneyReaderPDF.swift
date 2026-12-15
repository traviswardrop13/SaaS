#if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
import SwiftUI
import CoreText
import PDFKit
import UniformTypeIdentifiers

/// The renderer receives only the selected page and optional artwork.
/// No source prompt, profile label or original camera file enters the PDF.
@MainActor enum JourneyReaderPDF {
    enum Problem: Error {case picture, document, text}
    private static let navy = CGColor(red:0.10,green:0.16,blue:0.26,alpha:1)
    private static let teal = CGColor(red:0.015,green:0.34,blue:0.36,alpha:1)
    private static let mint = CGColor(red:0.87,green:0.96,blue:0.93,alpha:1)
    private static let honey = CGColor(red:1,green:0.91,blue:0.66,alpha:1)

    private static func render<Art:View>(_ content:Art, size:CGSize) -> CGImage? {
        let page = content.frame(width:size.width,height:size.height)
            .environment(\.colorScheme,.light)
            .environment(\.scenePhase,.inactive)
        if #available(iOS 16.0,macOS 13.0,*) {
            let image = ImageRenderer(content:page)
            image.scale=2
            return image.cgImage
        }
        #if os(iOS)
        let controller = UIHostingController(rootView:page)
        let box = CGRect(origin:.zero,size:size)
        controller.view.frame=box
        controller.view.backgroundColor = .clear
        controller.view.layoutIfNeeded()
        let format=UIGraphicsImageRendererFormat()
        format.scale=2
        return UIGraphicsImageRenderer(size:size,format:format).image {
            controller.view.layer.render(in:$0.cgContext)
        }.cgImage
        #else
        return nil
        #endif
    }

    static func picture(_ leaf:JourneyReaderBook.Leaf,png:Data?) -> CGImage? {
        render(JourneyReaderPicture(leaf:leaf,png:png),size:CGSize(width:536,height:400))
    }

    static func make(_ book:JourneyReaderBook,png:Data?,art:[Int:CGImage]=[:]) async throws -> Data {
        let data=NSMutableData()
        var sheet=CGRect(x:0,y:0,width:612,height:792)
        guard let consumer=CGDataConsumer(data:data),
              let context=CGContext(consumer:consumer,mediaBox:&sheet,nil),
              let avatar=render(StudioJourneyAvatar(png:png,pose:"idle"),size:CGSize(width:96,height:96)) else {
            throw Problem.document
        }
        do {
            for leaf in book.leaves {
                try Task.checkCancellation()
                try autoreleasepool {
                    guard let illustration = art[leaf.number] ?? picture(leaf,png:png) else {throw Problem.picture}
                    context.beginPDFPage(nil)
                    defer {context.endPDFPage()}
                    context.addDestination("leaf-\(leaf.number)" as CFString,at:CGPoint(x:0,y:792))
                    let canvas=Page(context:context)
                    canvas.shape(36,29,56,56,28,mint)
                    context.draw(avatar,in:canvas.box(41,34,46,46))
                    try canvas.text(book.activity.title,x:105,top:32,width:469,height:51,
                                    face:"Georgia-Bold",size:22,color:navy)
                    let wide=CGFloat(illustration.width)/CGFloat(illustration.height)
                    let width=min(536,400*wide),height=min(400,536/wide)
                    let imageBox=canvas.box((612-width)/2,96+(400-height)/2,width,height)
                    context.saveGState()
                    context.addPath(CGPath(roundedRect:imageBox,cornerWidth:15,cornerHeight:15,transform:nil))
                    context.clip()
                    context.draw(illustration,in:imageBox)
                    context.restoreGState()
                    try canvas.text(leaf.step.text,x:40,top:516,width:532,height:120,
                                    face:"Georgia",size:21,color:navy,word:leaf.step.word)
                    let i=leaf.number, right=book.length+1
                    if i==2 {
                        try canvas.link(book.fork.left,to:3,top:645,fill:honey)
                        try canvas.link(book.fork.right,to:right,top:685,fill:mint)
                    } else if i==book.length || i==book.leaves.count {
                        try canvas.text("The end",x:40,top:640,width:535,height:30,
                                        face:"Georgia-BoldItalic",size:21,color:navy)
                        let other=i==book.length ? right:3
                        try canvas.link("Read the other ending",to:other,top:683,fill:mint)
                    } else {
                        try canvas.link("Continue",to:i+1,top:676,fill:mint)
                    }
                    try canvas.text("Sona",x:40,top:737,width:64,height:20,
                                    face:"AvenirNext-Bold",size:13,color:teal)
                    try canvas.text("Page \(i) of \(book.leaves.count)",x:480,top:737,width:96,height:20,
                                    face:"AvenirNext-DemiBold",size:13,color:navy)
                }
                await Task.yield()
            }
        } catch {
            context.closePDF()
            throw error
        }
        context.closePDF()
        try Task.checkCancellation()
        guard PDFDocument(data:data as Data)?.pageCount == book.leaves.count else {throw Problem.document}
        return data as Data
    }

    private struct Page {
        let context: CGContext
        func box(_ x:CGFloat,_ top:CGFloat,_ w:CGFloat,_ h:CGFloat)->CGRect {
            CGRect(x:x,y:792-top-h,width:w,height:h)
        }

        func shape(_ x:CGFloat,_ top:CGFloat,_ w:CGFloat,_ h:CGFloat,_ radius:CGFloat,_ fill:CGColor) {
            context.saveGState()
            context.addPath(CGPath(roundedRect:box(x,top,w,h),cornerWidth:radius,cornerHeight:radius,transform:nil))
            context.setFillColor(fill)
            context.fillPath()
            context.restoreGState()
        }

        @MainActor func link(_ label:String,to page:Int,top:CGFloat,fill:CGColor) throws {
            shape(38,top,536,36,10,fill)
            try text(label,x:52,top:top+4,width:379,height:29,face:"AvenirNext-DemiBold",size:15,color:navy)
            try text("Turn to page \(page)",x:440,top:top+8,width:131,height:21,
                     face:"AvenirNext-Bold",size:14,color:teal)
            context.setDestination("leaf-\(page)" as CFString,for:box(38,top,536,36))
        }

        /// Keep captions selectable and reduce the font on unusually long
        /// lines. Refuse to export a page if a word would be clipped.
        @MainActor func text(_ s:String,x:CGFloat,top:CGFloat,width:CGFloat,height:CGFloat,
                             face:String,size:CGFloat,color:CGColor,word:String?=nil) throws {
            let range=CFRange(location:0,length:0)
            for scale in stride(from:size,through:10,by:-0.5) {
                let font=CTFontCreateWithName(face as CFString,scale,nil)
                let value=NSMutableAttributedString(string:s,attributes:[
                    NSAttributedString.Key(kCTFontAttributeName as String):font,
                    NSAttributedString.Key(kCTForegroundColorAttributeName as String):color
                ])
                if let word,let r=s.range(of:"\\b"+NSRegularExpression.escapedPattern(for:word)+"\\b",
                                           options:[.caseInsensitive,.regularExpression]) {
                    value.addAttribute(NSAttributedString.Key(kCTFontAttributeName as String),
                                       value:CTFontCreateWithName("Georgia-Bold" as CFString,scale,nil),
                                       range:NSRange(r,in:s))
                    value.addAttribute(NSAttributedString.Key(kCTForegroundColorAttributeName as String),value:teal,
                                       range:NSRange(r,in:s))
                }
                let setter=CTFramesetterCreateWithAttributedString(value)
                let path=CGPath(rect:box(x,top,width,height),transform:nil)
                let frame=CTFramesetterCreateFrame(setter,range,path,nil)
                guard CTFrameGetVisibleStringRange(frame).length==value.length else {continue}
                context.saveGState()
                context.textMatrix = .identity
                CTFrameDraw(frame,context)
                context.restoreGState()
                return
            }
            throw Problem.text
        }
    }
}

@MainActor struct JourneyReaderPrintPreview: View {
    let book: JourneyReaderBook
    let png: Data?
    let art: [Int:CGImage]
    @Environment(\.dismiss) private var dismiss
    @State private var file: StoryFile?
    @State private var saving = false
    @State private var issue: String?

    struct StoryFile: FileDocument {
        static var readableContentTypes:[UTType] {[.pdf]}
        let data: Data
        init(_ data:Data) {self.data=data}
        init(configuration: ReadConfiguration) throws {
            guard let data=configuration.file.regularFileContents else {throw CocoaError(.fileReadCorruptFile)}
            self.data=data
        }
        func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
            FileWrapper(regularFileWithContents:data)
        }
    }

    var body: some View {
        VStack(spacing:10) {
            HStack {
                Text("Storybook").font(.headline)
                Spacer()
                Button("Done") {dismiss()}.frame(minHeight:44)
            }.padding(.horizontal,16)
            if let file {
                Pages(bytes:file.data)
                Text("Includes both endings and the artwork shown here. Check every page before sharing.")
                    .font(.footnote).foregroundColor(.secondary)
                    .fixedSize(horizontal:false,vertical:true).padding(.horizontal,16)
                HStack(spacing:20) {
                    #if os(iOS)
                    PrintButton(data:file.data) {issue="Couldn’t print. You can save the PDF instead."}
                        .fixedSize().frame(minHeight:44)
                    #else
                    Button {
                        guard let doc=PDFDocument(data:file.data),
                              let job=doc.printOperation(for:.shared,scalingMode:.pageScaleToFit,autoRotate:true) else {
                            issue="Couldn’t print. You can save the PDF instead."
                            return
                        }
                        job.showsPrintPanel=true
                        job.run()
                    } label: {Label("Print",systemImage:"printer")}
                    #endif
                    Button {saving=true} label: {
                        Label("Save PDF",systemImage:"square.and.arrow.down")
                            .frame(minHeight:44)
                    }
                }.padding(.bottom,12)
            } else if issue==nil {
                Spacer()
                ProgressView("Preparing pages…")
                Spacer()
            }
            if let issue {Text(issue).font(.callout).padding()}
        }
        .buttonStyle(.plain)
        .privacySensitive()
        #if os(macOS)
        .frame(minWidth:540,idealWidth:670,minHeight:540,idealHeight:760)
        #endif
        .task {
            do {
                let bytes=try await JourneyReaderPDF.make(book,png:png,art:art)
                if !Task.isCancelled {file=StoryFile(bytes)}
            } catch {
                if !Task.isCancelled {issue="Couldn’t make the book. Your original pages are safe."}
            }
        }
        .fileExporter(isPresented:$saving,document:file,contentType:.pdf,defaultFilename:"Sona Story") { result in
            if case .failure(let error) = result,(error as? CocoaError)?.code != .userCancelled {
                issue="Couldn’t save the book. Try another folder."
            }
        }
    }

    private static func makePages(_ data:Data) -> PDFView {
        let view=PDFView()
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.autoScales=true
        view.document=PDFDocument(data:data)
        return view
    }
    #if os(iOS)
    private struct Pages: UIViewRepresentable {
        let bytes: Data
        func makeUIView(context:Context) -> PDFView {JourneyReaderPrintPreview.makePages(bytes)}
        func updateUIView(_ view:PDFView,context:Context) {}
    }
    private struct PrintButton: UIViewRepresentable {
        let data: Data
        let onError: () -> Void
        func makeUIView(context: Context) -> UIButton {
            var config=UIButton.Configuration.plain()
            config.title="Print"
            config.image=UIImage(systemName:"printer")
            config.imagePadding=6
            return UIButton(configuration:config,primaryAction:UIAction { action in
                guard let view=action.sender as? UIView,
                      UIPrintInteractionController.isPrintingAvailable,
                      UIPrintInteractionController.canPrint(data) else {onError();return}
                let printer=UIPrintInteractionController.shared
                let info=UIPrintInfo(dictionary:nil)
                info.jobName="Sona Story"
                info.outputType = .general
                printer.printInfo=info
                printer.printingItem=data
                let completion:UIPrintInteractionController.CompletionHandler = {controller,_,error in
                    controller.printingItem=nil
                    if error != nil {onError()}
                }
                let shown=view.traitCollection.userInterfaceIdiom == .pad
                    ? printer.present(from:view.bounds,in:view,animated:true,completionHandler:completion)
                    : printer.present(animated:true,completionHandler:completion)
                if !shown {printer.printingItem=nil;onError()}
            })
        }
        func updateUIView(_ button:UIButton,context:Context) {}
    }
    #else
    private struct Pages: NSViewRepresentable {
        let bytes: Data
        func makeNSView(context:Context) -> PDFView {JourneyReaderPrintPreview.makePages(bytes)}
        func updateNSView(_ view:PDFView,context:Context) {}
    }
    #endif
}
#endif
