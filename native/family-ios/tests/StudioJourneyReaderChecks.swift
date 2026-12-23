import AppKit
import SwiftUI
import PDFKit

@main @MainActor enum JourneyReaderChecks {
    struct Fixture: Decodable {
        let id: String
        let brief: StudioOriginalBrief
        let manuscript: StudioManuscript
    }
    static func main() async throws {
        _ = NSApplication.shared
        let work = CommandLine.arguments.dropFirst().first.map { URL(fileURLWithPath:$0) }
        let data = try Data(contentsOf:Bundle.main.url(forResource:"StudioShowcase",withExtension:"json")!)
        let fixtures = try JSONDecoder().decode([Fixture].self,from:data)
        let icon = ImageRenderer(content: Circle().fill(Color.purple).frame(width:112,height:112))
        let png = NSBitmapImageRep(cgImage:icon.cgImage!).representation(using:.png,properties:[:])!
        let line = "The cat found a caterpillar."
        let cue = JourneyReaderCue(text:line,target:"cat")
        let reading = cue.caption(highlight:NSRange(location:4,length:3))
        precondition(String(reading.characters) == line)
        precondition(reading.runs.filter { $0.underlineStyle != nil }.count == 1)
        precondition(reading.runs.filter { $0.backgroundColor != nil }.count == 1)
        precondition(cue.validated(NSRange(location:NSNotFound,length:15)) == nil)
        precondition(cue.validated(NSRange(location:5,length:Int.max)) == nil)
        let quiet = JourneyReaderVoice()
        if let picked=quiet.selected {
            precondition(picked.language.hasPrefix("en-"))
            precondition(!picked.identifier.contains("eloquence") && !picked.identifier.contains("Albert"))
            quiet.speakerID=quiet.voices.last!.identifier
            precondition(quiet.selected?.identifier==quiet.speakerID)
            print("PASS installed voice selection and fallback",picked.name)
        }
        quiet.toggle("")
        quiet.stop()
        precondition(quiet.phase == .quiet && quiet.range == nil)
        var pages = 0
        for item in fixtures {
            let activity = StudioOriginal.compile(item.brief,item.manuscript)!
            guard activity.kind == "book" else {
                precondition(JourneyReaderBook(activity) == nil)
                continue
            }
            let book = JourneyReaderBook(activity)!
            let steps = activity.steps + activity.fork!.alternate
            precondition(book.leaves.count == steps.count)
            for alternate in [false,true] {
                var cursor = ReviewStoryPage()
                let chapter = activity.reading(alternate:alternate)
                for (i,step) in chapter.steps.enumerated() {
                    precondition(cursor.index == i && book.leaf(cursor).step == step)
                    precondition(book.leaf(cursor).number == (i+1+(alternate && i>=2 ? activity.steps.count-2:0)))
                    if i == 1 {
                        precondition(cursor.turning(.next,in:activity) == cursor)
                        cursor = cursor.turning(.choose(alternate),in:activity)
                    } else if i+1 < chapter.steps.count {
                        cursor = cursor.turning(.next,in:activity)
                    }
                }
                var attempts = 0
                var recorded: Bool?
                let save: (Bool)->Void = { right in
                    attempts += 1
                    if attempts > 1 {recorded=right}
                }
                book.finish(ReviewStoryPage(),onFinish:save)
                precondition(attempts == 0)
                book.finish(cursor,onFinish:save)
                precondition(attempts == 1 && recorded == nil)
                book.finish(cursor,onFinish:save)
                precondition(attempts == 2 && recorded == alternate)
                precondition(cursor.turning(.otherEnding,in:activity).alternate != alternate)
                precondition(cursor.turning(.restart,in:activity) == ReviewStoryPage())
            }
            for leaf in book.leaves {
                precondition(leaf.frame.actors.contains(where: \.visible))
                let animated = leaf.posed(4.0)
                precondition(animated.actors.map(\.art) == leaf.frame.actors.map(\.art))
            }
            let bytes = try await JourneyReaderPDF.make(book, png:png)
            let file = PDFDocument(data:bytes)!
            precondition(file.pageCount == steps.count)
            for i in steps.indices {
                let text = file.page(at:i)!.string ?? ""
                precondition(text.lowercased().contains(steps[i].word.lowercased()))
                precondition(text.contains(steps[i].text.split(separator:" ").last!.filter(\.isLetter)))
                precondition(file.page(at:i)?.annotations.count == (i == 1 ? 2:1))
                let caption = JourneyReaderCaption(step:steps[i],highlight:nil)
                    .frame(width:260).fixedSize(horizontal:false,vertical:true).background(Color.white)
                let rendered = ImageRenderer(content:caption)
                precondition((rendered.cgImage?.height ?? 0) > 12)
            }
            pages += file.pageCount
            if item.id == "31", let work {
                try bytes.write(to:work.appendingPathComponent("book.pdf"))
                for width:CGFloat in [286,390,590] {
                    let reader = StudioJourneyReader(activity:activity,png:png,hero:"Nim") { _ in fatalError() }
                    let body = reader.frame(width:width).fixedSize(horizontal:false,vertical:true)
                        .environment(\.dynamicTypeSize,width==286 ? .accessibility1:.large)
                        .environment(\.scenePhase,.inactive)
                        .padding(12).background(.white)
                    let shot = ImageRenderer(content:body)
                    guard let cg = shot.cgImage else {fatalError("Reader failed to draw")}
                    precondition(cg.width == Int(width+24) && cg.height>300)
                    let data = NSBitmapImageRep(cgImage:cg).representation(using:.png,properties:[:])!
                    try data.write(to:work.appendingPathComponent("reader-\(Int(width)).png"))
                }
            }
        }
        precondition(pages==76)
        let journeyData=try Data(contentsOf:Bundle.main.url(forResource:"StudioJourney",withExtension:"json")!)
        let episode=try JSONDecoder().decode([Fixture].self,from:journeyData).first { $0.brief.kind=="book" }!
        let personal=JourneyReaderBook(StudioOriginal.compile(episode.brief,episode.manuscript)!)!
        let drawingPage=personal.leaves.first(where: \.hasHero)!
        let marked=JourneyReaderPDF.picture(drawingPage,png:png)!
        let plain=JourneyReaderPDF.picture(drawingPage,png:nil)!
        func bytes(_ image:CGImage)->Data {NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:])!}
        precondition(bytes(marked) != bytes(plain))
        let variant=try await JourneyReaderPDF.make(personal,png:png,art:[2:marked])
        let file=PDFDocument(data:variant)!
        precondition(file.pageCount==personal.leaves.count)
        if let work {
            let original=try await JourneyReaderPDF.make(personal,png:nil)
            try original.write(to:work.appendingPathComponent("Lumi-and-the-Lost-Song.pdf"))
            try variant.write(to:work.appendingPathComponent("journey.pdf"))
            try bytes(marked).write(to:work.appendingPathComponent("drawing.png"))
        }
        print("PASS drawing appears on the hero actor, illustrated override and clickable print choices")
        print("PASS \(pages) illustrated pages in 10 printable books, both branches and replay navigation")
    }
}
