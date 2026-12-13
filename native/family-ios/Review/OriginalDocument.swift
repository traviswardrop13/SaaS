import Foundation

/// The creative prompt is deliberately absent from the portable file. Import
/// checks both the textual manuscript and all the executable scenes.
struct OriginalDocument: Codable, Equatable {
    var kind: String
    var sound: String
    var length: Int
    var manuscript: StudioManuscript

    static let limit = 128 * 1024
    private static let context = "Review this original project."
    enum Failure: LocalizedError {
        case file, invalid, answer, oversize, project(String)
        var errorDescription: String? {
            switch self {
            case .file: return "Choose a Sona project JSON file saved by this workshop."
            case .invalid: return "The project needs a complete, safe manuscript. Check the words, scenes and rules."
            case .answer: return "Paste the manuscript JSON by itself. Include the title, pages and both choice fields."
            case .oversize: return "Choose a project smaller than 128 KB."
            case .project(let issue): return issue
            }
        }
    }

    var brief: StudioOriginalBrief {
        StudioOriginalBrief(kind:kind,sound:sound,length:length,idea:Self.context)
    }
    var book: Bool { kind == "book" }
    var count: Int { book ? 2 * length - 2 : length }
    var cues: [String] { StudioOriginal.words(brief) }
    func compile() -> StudioActivity? {
        guard kind == "game" || book, [4,6].contains(length), manuscript.pages.count == count else { return nil }
        return StudioOriginal.compile(brief,manuscript)
    }

    static func blank(kind:String, sound:String, length:Int) -> Self {
        let book=kind=="book"
        let pages=(0..<(book ? 2 * length - 2 : length)).map { i in
            StudioManuscript.Page(text:"", script: !book && i > 0 ? "=" : "scene CCEBFF 7ECFB8")
        }
        return Self(kind:kind,sound:sound,length:length,
            manuscript: StudioManuscript(title:"",pages:pages,left:"",right:""))
    }

    func resolved(_ index:Int) -> String {
        guard manuscript.pages.indices.contains(index) else { return "" }
        var slot=index
        while slot>0 && manuscript.pages[slot].script.trimmingCharacters(in:.whitespacesAndNewlines)=="=" { slot-=1 }
        return manuscript.pages[slot].script
    }

    func pathIndex(_ number:Int, alternate:Bool) -> Int {
        book && number >= 2 && alternate ? length + number - 2 : number
    }

    /// Local drafts may be incomplete. Keep the same schema, page and input
    /// limits as the editor, but never mark a draft playable or shareable.
    private struct Draft: Codable {
        let format: String
        let document: OriginalDocument
    }
    private static let draftTag = "sona-workshop-draft-v1"
    var editable:Bool {
        guard kind=="game" || book, [4,6].contains(length),
              manuscript.pages.count==count, sound.utf8.count<24, cues.count==count,
              manuscript.title.count<=52, manuscript.left.count<=36, manuscript.right.count<=36,
              book || (manuscript.left.isEmpty && manuscript.right.isEmpty) else {return false}
        return manuscript.pages.allSatisfy { $0.text.count<=150 && $0.script.count<=3200 }
    }
    func draftData() throws -> Data {
        guard editable else {throw Failure.invalid}
        let data=try JSONEncoder().encode(Draft(format:Self.draftTag,document:self))
        guard data.count<=Self.limit else {throw Failure.oversize}
        return data
    }

    /// Give the adult a specific place to fix a failed validation without
    /// quoting arbitrary text from an untrusted response.
    func issue() -> String {
        guard (kind=="game" || book), [4,6].contains(length) else {return "Choose a supported project type and length."}
        let words=cues
        guard words.count==count else {return "Choose a supported practice sound."}
        let m=manuscript
        guard m.pages.count==count else {
            return book ? "Include exactly \(count) scenes, with two opening pages shared by both paths." : "Include exactly \(count) game turns."
        }
        func readable(_ s:String,_ max:Int)->Bool {
            !s.isEmpty && s.utf16.count<=max && s.trimmingCharacters(in:.whitespaces)==s &&
                s.range(of:"[^a-zA-Z '‘’“”,.!?…—–-]",options:.regularExpression)==nil
        }
        if !readable(m.title,52) {return "Write a title of up to 52 characters in plain English. Omit numbers and extra spaces."}
        if book && (!readable(m.left,36) || !readable(m.right,36) || m.left.lowercased()==m.right.lowercased()) {
            return "Write two different choices in plain English, up to 36 characters each."
        }
        if !book && (!m.left.isEmpty || !m.right.isEmpty) {return "For a game, leave both choice labels empty."}
        var seen=Set<String>(),total=0
        for (i,p) in m.pages.enumerated() {
            let unit=book ? (i>=length ? "Second path, page \(i-length+3)" : "Page \(i+1)") : "Turn \(i+1)"
            if !readable(p.text,150) || !p.text.lowercased().split(whereSeparator:{!$0.isLetter}).contains(Substring(words[i])) {
                return "\(unit) needs a line with the word “\(words[i])” in plain English, up to 150 characters. Omit numbers and extra spaces."
            }
            let src=resolved(i)
            total+=src.utf16.count
            if total>16000 {return "\(unit) takes the project over 16,000 characters of code. Linked turns count too."}
            if book && (!seen.insert(src).inserted || p.script=="=") {return "\(unit) needs its own illustration."}
            if !book {seen.insert(src)}
            if let problem=StudioOriginal.scriptError(src,book:book) {return unit+". "+problem}
        }
        if !book && seen.count<2 {return "Give at least two turns different gameplay."}
        if book && m.pages[length-1].text==m.pages.last?.text {return "Write a different ending for each path."}
        return "Check for personal details, repeated scenes and unsupported words. Use plain English without links or numbers."
    }

    /// Only the bundled, trusted examples include an original prompt. Even
    /// those prompts are discarded as soon as we open the document.
    private struct Example: Decodable { let brief: StudioOriginalBrief; let manuscript: StudioManuscript }
    static func open(_ url:URL) throws -> Self {try read(url,allowDraft:false).document}
    static func read(_ url:URL,allowDraft:Bool) throws -> (document:Self,draft:Bool) {
        guard url.isFileURL, url.pathExtension.lowercased()=="json" else { throw Failure.file }
        let info=try url.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey])
        guard info.isRegularFile==true, let n=info.fileSize, n>0 else { throw Failure.file }
        guard n<=limit else { throw Failure.oversize }
        let handle=try FileHandle(forReadingFrom:url)
        defer { try? handle.close() }
        guard let bytes=try handle.read(upToCount:limit+1), bytes.count==n else { throw Failure.file }
        if allowDraft,let draft=try? JSONDecoder().decode(Draft.self,from:bytes),draft.format==draftTag {
            guard draft.document.editable else {throw Failure.file}
            return (draft.document,true)
        }
        let project: Self
        if let decoded=try? JSONDecoder().decode(Self.self,from:bytes) { project=decoded }
        else if let demo=try? JSONDecoder().decode(Example.self,from:bytes) {
            project=Self(kind:demo.brief.kind,sound:demo.brief.sound,length:demo.brief.length,manuscript:demo.manuscript)
        } else { throw Failure.file }
        guard project.compile()?.isValid == true else { throw Failure.project(project.issue()) }
        return (project,false)
    }

    static func fromReply(_ input:String, for brief:StudioOriginalBrief) throws -> Self {
        guard input.utf8.count <= limit else { throw Failure.oversize }
        var data=input.trimmingCharacters(in:.whitespacesAndNewlines)
        if data.hasPrefix("```"), data.hasSuffix("```"), let eol=data.firstIndex(of:"\n"), data.distance(from:eol,to:data.endIndex)>3 {
            data=String(data[eol...].dropLast(3)).trimmingCharacters(in:.whitespacesAndNewlines)
        }
        guard let model=try? JSONDecoder().decode(StudioManuscript.self,from:Data(data.utf8)) else { throw Failure.answer }
        let project=Self(kind:brief.kind,sound:brief.sound,length:brief.length,manuscript:model)
        guard StudioOriginal.compile(brief,model)?.isValid==true, project.compile()?.isValid==true else { throw Failure.project(project.issue()) }
        return project
    }

    func export() throws -> Data {
        guard compile()?.isValid==true else { throw Failure.invalid }
        let encoder=JSONEncoder()
        encoder.outputFormatting=[.prettyPrinted,.sortedKeys,.withoutEscapingSlashes]
        let bytes=try encoder.encode(self)
        guard bytes.count<=Self.limit else { throw Failure.oversize }
        return bytes
    }
}

/// Round-trips unrecognized commands as text. Dragging a sprite only updates
/// its own declaration. The same opcodes feed the live renderer and export.
struct OriginalScene {
    struct Actor: Identifiable, Equatable {
        var id:String, icon:String
        var x:Int, y:Int, size:Int
        var fx:String
        var hidden:Bool
        var line:String {
            "put \(id) \(icon) \(x) \(y) \(size) \(fx)" + (hidden ? " hidden" : "")
        }
    }
    struct Rule: Identifiable { var id:Int; var source:String }
    private var lines:[String]
    init(_ program:String) { lines=program.components(separatedBy:"\n") }
    var source:String { lines.joined(separator:"\n") }
    var actors:[Actor] {
        var seen=Set<String>()
        return lines.compactMap { line -> Actor? in
            let t=line.split(whereSeparator:\.isWhitespace).map(String.init)
            guard (6...8).contains(t.count), t[0]=="put",
                  let x=Int(t[3]),let y=Int(t[4]),let size=Int(t[5]),
                  (0...100).contains(x),(0...100).contains(y),(6...40).contains(size),
                  t[1].utf8.count<=16,t[2].count==1,seen.count<12,seen.insert(t[1]).inserted else { return nil }
            return Actor(id:t[1],icon:t[2],x:x,y:y,size:size,fx:t.count>6 && t[6] != "hidden" ? t[6] : "still",hidden:t.last=="hidden")
        }
    }
    private func first(_ key:String) -> Int? {
        lines.firstIndex { line in
            let text=line.split(whereSeparator:\.isWhitespace).joined(separator:" ")
            return text==key || text.hasPrefix(key+" ")
        }
    }
    var hint:String {
        guard let i=first("say") else { return "" }
        return String(lines[i].trimmingCharacters(in:.whitespaces).dropFirst(4))
    }
    var rules:[Rule] {
        lines.enumerated().compactMap { i,line in
            line.trimmingCharacters(in:.whitespaces).hasPrefix("on ") ? Rule(id:i,source:line) : nil
        }
    }
    var colors:[String] {
        if let i=first("scene") {
            let parts=lines[i].split(whereSeparator:\.isWhitespace)
            if parts.count==3 { return parts.dropFirst().map(String.init) }
        }
        return ["CCEBFF","7ECFB8"]
    }
    mutating func palette(_ sky:String,_ ground:String) {
        let line="scene \(sky) \(ground)"
        if let i=first("scene"){ lines[i]=line } else { lines.insert(line,at:0) }
    }
    mutating func setHint(_ value:String) {
        let line="say "+value
        if let i=first("say") { lines[i]=line }
        else { lines.insert(line,at:first("on") ?? lines.count) }
    }
    mutating func update(_ actor:Actor) {
        if let i=first("put "+actor.id) { lines[i]=actor.line }
        else {
            let i=["draw","var","say","on"].compactMap { first($0) }.min() ?? lines.count
            lines.insert(actor.line,at:i)
        }
    }
    mutating func add(icon:String) -> String? {
        let used=actors
        guard used.count<12, let n=(1...24).first(where:{ k in !used.contains(where:{ $0.id=="p\(k)" }) }) else { return nil }
        let positions=[(23,52),(77,52),(50,24),(50,78),(23,19),(77,19),(23,83),(77,83),(50,52),(10,34),(90,34),(50,39)]
        let xy=positions.first(where:{ x,y in !used.contains(where:{ abs($0.x-x)<12 && abs($0.y-y)<14 }) }) ?? (50,50)
        let actor=Actor(id:"p\(n)",icon:icon,x:xy.0,y:xy.1,size:18,fx:"still",hidden:false)
        update(actor)
        return actor.id
    }
    private func draws(_ line:String,_ id:String) -> Bool {
        let t=line.split(whereSeparator:\.isWhitespace)
        return t.count>=2 && t[0]=="draw" && t[1]==id
    }
    func shapes(for id:String)->[StudioOriginal.Shape] {
        lines.filter {draws($0,id)}.prefix(24).compactMap { line in
            let t=line.split(whereSeparator:\.isWhitespace).map(String.init)
            guard (8...20).contains(t.count) else {return nil}
            let pts=t.dropFirst(4).compactMap(Int.init)
            guard pts.count==t.count-4, pts.allSatisfy({(0...100).contains($0)}) else {return nil}
            return StudioOriginal.Shape(kind:t[2],color:t[3],points:pts.map(Double.init))
        }
    }
    mutating func replaceArt(_ id:String, with layers:[StudioOriginal.Shape]) {
        lines=lines.filter { !draws($0,id) }
        let i=["var","say","on"].compactMap { first($0) }.min() ?? lines.count
        let commands=layers.map { layer in
            let coords=layer.points.map { String(Int($0)) }.joined(separator:" ")
            return "draw "+id+" "+layer.kind+" "+layer.color+" "+coords
        }
        lines.insert(contentsOf:commands,at:i)
    }
    mutating func remove(_ actor:Actor) {
        replaceArt(actor.id,with:[])
        if let i=first("put "+actor.id) { lines.remove(at:i) }
    }
    mutating func addRule(_ line:String) { lines.append(line) }
    mutating func removeRule(at i:Int) {
        if lines.indices.contains(i) && lines[i].trimmingCharacters(in:.whitespaces).hasPrefix("on ") {lines.remove(at:i)}
    }
}
