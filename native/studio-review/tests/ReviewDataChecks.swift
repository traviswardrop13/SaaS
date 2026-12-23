import Foundation
@main enum ReviewDataChecks {
 static func main() throws {
    let pairs = ReviewPair.load()
    precondition(pairs.count == 50, "Missing the trial data for on-device review")
    precondition(Set(pairs.map(\.id)).count == 50)
    precondition(pairs.filter { $0.first == "clear" }.count == 42)
    precondition(pairs.filter { $0.first == "trapped" }.map(\.id) == ["16"])
    precondition(pairs.filter { $0.matches(" #16 ") }.map(\.id) == ["16"])
    precondition(pairs.first(where: { $0.id == "25" })!.matches("guitar"))
    precondition(pairs.filter { $0.matches("unknown-query-here") }.isEmpty)
    var scenes=0, rounds=0, pages=0
    for p in pairs {
        precondition(p.matches(p.current.manuscript.title) && p.matches(p.earlier.manuscript.title))
        precondition(p.matches("/"+p.current.brief.sound+"/"))
        precondition(p.current.brief == p.earlier.brief)
        precondition(p.current.manuscript != p.earlier.manuscript)
        for entry in [p.current,p.earlier] {
            let book=entry.brief.kind=="book"
            let words=StudioOriginal.words(entry.brief)
            precondition(p.words == words && p.matches(words[0]))
            let m=entry.manuscript
            guard let a=StudioOriginal.compile(entry.brief,m), StudioOriginal.read(a) else {fatalError(p.id)}
            for (i,row) in m.pages.enumerated() {
               scenes+=1
               precondition(row.script != "=" && row.text.lowercased().split(whereSeparator:{!$0.isLetter}).contains(Substring(words[i])))
               guard var s=StudioOriginal.start(row.script,book:book) else {fatalError("Start "+p.id)}
               if book {
                  precondition(StudioOriginal.events(row.script,state:s).isEmpty && !s.won);pages+=1
               } else {
                  for _ in 0..<16 where !s.won {
                     guard let move=StudioOriginal.hint(row.script,state:s), let next=StudioOriginal.act(row.script,state:s,event:move) else { fatalError("Hint "+p.id) }
                     s=next
                  }
                  precondition(s.won);rounds+=1
               }
            }
        }
    }
    precondition(scenes==500 && rounds==348 && pages==152)
    print("PASS both native versions · 100 validated manuscripts · 348 rounds finished · 152 book pages · matched sound, words and search")
 }
}
