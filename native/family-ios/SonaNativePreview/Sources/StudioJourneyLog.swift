#if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
import Foundation
import ImageIO

/// The journey belongs to an unlocked editor. A completed round records a
/// story event only. This type deliberately has no access to speech credit.
struct JourneyLog: Codable, Equatable {
    enum Problem: LocalizedError {
        case missing, damaged, full, duplicate, privacy, locked, stale, length
        var errorDescription: String? {
            switch self {
            case .missing:return "Lantern Bay is missing from this build."
            case .damaged:return "This adventure could not be opened safely. The original is still on this device."
            case .full:return "This journey has twelve chapters. Remove a chapter to make space."
            case .duplicate:return "This chapter is already on your map."
            case .privacy:return "Use only made-up characters and places. Leave out names, contact details and health information."
            case .locked:return "Finish the previous chapter to unlock this one."
            case .stale:return "Your journey changed. Reopen the chapter to continue."
            case .length:return "Shorten the idea a little to leave room for the story so far."
            }
        }
    }
    struct Episode: Codable, Equatable, Identifiable {
        let activity: StudioActivity
        var cleared=0
        var endings=0
        var right=false
        var casting=[String:String]()
        var id:String {activity.id}
        var isBook:Bool {activity.kind=="book"}
        var done:Bool {isBook ? endings != 0 : cleared == activity.steps.count}
        var choice:String? {
            guard done,let branch=activity.fork else {return nil}
            return right ? branch.right : branch.left
        }
        var ending:String? {
            guard done else {return nil}
            return activity.reading(alternate:right).steps.last?.text
        }
    }
    private(set) var format=1
    var place="Lantern Bay"
    var hero="Lumi"
    var png:Data?
    var episodes=[Episode]()
    var next:Int { episodes.firstIndex { !$0.done } ?? episodes.count }
    var rewards:[String] { episodes.prefix(next).map { $0.activity.title } }
    static var rewardSymbols:[String] {["star.fill","music.note","sun.max.fill","paperplane.fill","moon.stars.fill","heart.fill","cloud.fill","leaf.fill","sparkles","crown.fill","snowflake","gift.fill"]}
    static func lantern() throws -> Self {
        struct Chapter:Decodable {let brief:StudioOriginalBrief;let manuscript:StudioManuscript}
        let url=Bundle.main.url(forResource:"StudioJourney",withExtension:"json",subdirectory:"Content") ??
            Bundle.main.url(forResource:"StudioJourney",withExtension:"json")
        guard let url else {throw Problem.missing}
        let items=try JSONDecoder().decode([Chapter].self,from:Data(contentsOf:url))
        var log=Self()
        for chapter in items {
            guard let game=StudioOriginal.compile(chapter.brief,chapter.manuscript) else {throw Problem.missing}
            try log.add(game)
        }
        guard items.count==3 else {throw Problem.missing}
        return log
    }
    static func fictional(_ value:String,label:String="")->Bool {
        let s=value.trimmingCharacters(in:.whitespacesAndNewlines)
        return !s.isEmpty && s==value && s.utf16.count<=34 &&
            s.range(of:"^[A-Za-z][A-Za-z '-]*$",options:.regularExpression) != nil &&
            !StudioManuscript.mentions(label,in:s) &&
            StudioOriginal.validate(StudioOriginalBrief(kind:"game",sound:"R",length:4,idea:"Adventure with "+s+"."))
    }
    static func read(_ data:Data)throws -> Self {
        guard data.count<1_000_000, let log=try? JSONDecoder().decode(Self.self,from:data) else {throw Problem.damaged}
        try log.validate()
        return log
    }
    func encoded() throws -> Data {
        try validate()
        let data=try JSONEncoder().encode(self)
        guard data.count<1_000_000 else {throw Problem.full}
        return data
    }
    private func validate() throws {
        guard format==1,episodes.count<=12,Set(episodes.map(\.id)).count==episodes.count,
              Self.fictional(hero),Self.fictional(place) else {throw Problem.damaged}
        if let png {
            guard png.count<=262144, png.starts(with:[137,80,78,71,13,10,26,10]),
                  let src=CGImageSourceCreateWithData(png as CFData,nil), CGImageSourceGetCount(src)==1,
                  let properties=CGImageSourceCopyPropertiesAtIndex(src,0,nil) as? [CFString:Any],
                  let w=properties[kCGImagePropertyPixelWidth] as? Int,let h=properties[kCGImagePropertyPixelHeight] as? Int,
                  (1...512).contains(w),(1...512).contains(h),CGImageSourceCreateImageAtIndex(src,0,nil) != nil else {throw Problem.damaged}
        }
        for (i,ep) in episodes.enumerated(){
            guard ep.activity.isOriginal,ep.activity.isValid,StudioOriginal.read(ep.activity),
                  (0...ep.activity.steps.count).contains(ep.cleared),
                  !ep.isBook || ep.cleared==0,
                  (0...3).contains(ep.endings),
                  ep.isBook || ep.endings==0,
                  (!ep.right || ep.endings & 2 != 0),ep.endings != 2 || ep.right,
                  i<=next || !ep.done,
                  ep.casting.count<=ep.activity.steps.count else {throw Problem.damaged}
            for (key,value) in ep.casting {
                guard !ep.isBook,let index=Int(key),String(index)==key,ep.activity.steps.indices.contains(index),
                      let source=ep.activity.steps[index].script,let state=StudioOriginal.start(source,book:false),
                      state.actors.contains(where:{$0.id==value}) else {throw Problem.damaged}
            }
        }
    }
    mutating func add(_ activity:StudioActivity,playNext:Bool=false) throws {
        guard episodes.count<12 else {throw Problem.full}
        guard activity.isOriginal,activity.isValid,StudioOriginal.read(activity) else {throw Problem.damaged}
        guard !episodes.contains(where:{$0.id==activity.id || ($0.activity.steps==activity.steps && $0.activity.fork==activity.fork)}) else {throw Problem.duplicate}
        // New work is playable immediately, even with an unfinished example.
        // Resuming the old chapter restores its exact round and casting.
        let insertion=playNext ? next:episodes.count
        episodes.insert(Episode(activity:activity),at:insertion)
    }
    mutating func advance(_ i:Int,round:Int) throws {
        guard episodes.indices.contains(i),i<=next,!episodes[i].isBook,
              episodes[i].activity.steps.indices.contains(round),round<=episodes[i].cleared else {throw Problem.locked}
        episodes[i].cleared=max(episodes[i].cleared,round+1)
    }
    mutating func finish(_ i:Int,right:Bool=false) throws {
        guard episodes.indices.contains(i),i<=next else {throw Problem.locked}
        if episodes[i].isBook {
            episodes[i].endings |= right ? 2 : 1
            episodes[i].right=right
        } else if !episodes[i].done {throw Problem.locked}
    }
    /// Only text shown in the confirmation travels. No ID, voice, drawing,
    /// practice history or prior private brief is part of the sequel.
    func sequel(idea:String,kind:String,sound:String,label:String) throws -> StudioOriginalBrief {
        let request=idea.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !request.isEmpty,Self.fictional(hero,label:label),Self.fictional(place,label:label) else {throw Problem.privacy}
        var memory="In \(place), follow \(hero). Draw the same lead with actor id hero."
        if let choice=episodes.last(where:{$0.choice != nil})?.choice { memory+=" Last story choice was \(choice)." }
        if let ending=episodes.last(where:{$0.done})?.ending {memory+=" Last scene was \(ending)"}
        memory+=" Next, "+request
        guard memory.utf16.count<=600 else {throw Problem.length}
        let b=StudioOriginalBrief(kind:kind,sound:sound,length:4,idea:memory)
        guard !StudioManuscript.mentions(label,in:memory), StudioOriginal.validate(b) else {throw Problem.privacy}
        return b
    }
}
#endif
