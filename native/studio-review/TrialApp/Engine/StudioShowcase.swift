#if DEBUG && !SONA_STUDIO_SALES
import SwiftUI

/// Examples from fictional requests, available only in the adult review build.
/// Never used as a source for a new creation, a substitute for a failed
/// request, a profile lookup or a way around the normal review and save.
struct StudioShowcaseEntry: Decodable, Identifiable {
    let id, category: String
    let brief: StudioOriginalBrief
    let manuscript: StudioManuscript
    var label: String { category=="book" ? "Book" : category=="coloring" ? "Coloring" : "Game" }

    static func load() -> [Self] {
        let url=Bundle.main.url(forResource:"StudioShowcase",withExtension:"json",subdirectory:"Content")
            ?? Bundle.main.url(forResource:"StudioShowcase",withExtension:"json")
        guard let url,let data=try? Data(contentsOf:url),data.count<=4*1024*1024,
              let list=try? JSONDecoder().decode([Self].self,from:data),list.count<=100,
              Set(list.map(\.id)).count==list.count else {return []}
        return list.filter { ["game","book","coloring"].contains($0.category) &&
            ($0.category=="book" ? "book" : "game") == $0.brief.kind && !$0.manuscript.pages.isEmpty }
    }

    func matches(sound:String,category:String,query:String)->Bool {
        guard (sound.isEmpty || brief.sound==sound) && (category.isEmpty || self.category==category) else {return false}
        let terms=query.split(whereSeparator:{$0.isWhitespace})
        let text=[manuscript.title,brief.idea,brief.sound,label].joined(separator:" ")
        return terms.allSatisfy { text.localizedCaseInsensitiveContains(String($0)) }
    }
}

#endif
