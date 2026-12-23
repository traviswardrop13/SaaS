import Foundation

@main enum RehearsalChecks {
    static func main() throws {
        let root = URL(fileURLWithPath:"SonaNativePreview/Sources")
        let preview = try String(contentsOf:root.appendingPathComponent("StudioRehearsal.swift"), encoding:.utf8)
        let editor = try String(contentsOf:root.appendingPathComponent("StudioEditor.swift"), encoding:.utf8)
        precondition(editor.contains("StudioRehearsal(") && editor.contains("rehearsal = nil"))
        let composer = try String(contentsOf:root.appendingPathComponent("StudioOriginalEditor.swift"), encoding:.utf8)
        // Both creation surfaces must check practice eligibility before creating any game.
        for (source, actions) in [
            (editor, ["await StudioDirector.direct(brief", "StudioSamples.make(brief)"]),
            (composer, ["try await create(brief,proof)", "try await access.build(brief", "try await StudioJourneyLocalWriter.make(brief"])
        ] {
            guard let probe = source.range(of:"await checkSound(brief.sound)") else { throw CocoaError(.fileReadCorruptFile) }
            for action in actions {
                guard let call = source.range(of:action), probe.lowerBound < call.lowerBound else {
                    fatalError("Missing eligibility check before " + action)
                }
            }
        }
        let host = try String(contentsOf:root.appendingPathComponent("SonaNativePreviewApp.swift"), encoding:.utf8)
        precondition(host.contains("studioVisit = UUID()") && host.contains("owner.file + studioVisit.uuidString"))
        for forbidden in ["URLSession","StudioAPI","StudioLibrary","NativeReadingAccess","NativeSayPlayRound","speechGameProgress","gameRep","credit(","record(","openMicrophone","UserDefaults","FileManager"] {
            precondition(!preview.contains(forbidden),forbidden)
        }
        for board in ["StudioTreasureTurn(","StudioWorldTurn(","StudioPlayScene("] {precondition(preview.contains(board))}
        let shared = try String(contentsOf:root.appendingPathComponent("StudioPlay.swift"),encoding:.utf8)
        let turn = try String(contentsOf:root.appendingPathComponent("StudioWorldTurn.swift"),encoding:.utf8)
        precondition(shared.contains("StudioIllustration(") && shared.contains("StudioScriptBoard(source:program,book:true"))
        precondition(turn.contains("StudioScriptBoard(source:code,book:false"))
        let stage = try String(contentsOf:root.appendingPathComponent("StudioScriptBoard.swift"),encoding:.utf8)
        for forbidden in ["URLSession","StudioAPI","StudioLibrary","NativeReadingAccess","NativeSayPlayRound","speechGameProgress","gameRep","credit(","record(","openMicrophone","UserDefaults","FileManager"] {
            precondition(!stage.contains(forbidden),forbidden)
        }
        var pairs = 0
        for sound in StudioCatalog.shared.words.keys {
            for revision in [0,2] {
                for length in [4,6] {
                    let brief=StudioBrief(kind:"book",sound:sound,interests:["dinosaurs","space"],tone:"adventure",length:length,play:"find",revision:revision)
                    let book=StudioSamples.make(brief)
                    precondition(book.isValid && book.fork != nil)
                    let start=ReviewStoryPage(), choice=start.turning(.next,in:book)
                    precondition(start.turning(.choose(true),in:book)==start && choice.turning(.next,in:book)==choice)
                    for option in [true,false] {
                        var next=choice.turning(.choose(option),in:book)
                        precondition(next.index==2 && next.alternate==option && next.turning(.back,in:book)==choice)
                        for _ in 0..<length { next=next.turning(.next,in:book) }
                        precondition(next.index==length-1 && next.alternate==option)
                        let other=next.turning(.otherEnding,in:book)
                        precondition(other.index==2 && other.alternate != option)
                        precondition(next.turning(.restart,in:book)==start)
                        pairs+=1
                    }
                }
            }
        }
        print("PASS \(pairs) rehearsal endings and separation of adult previews from the practice session.")
    }
}
