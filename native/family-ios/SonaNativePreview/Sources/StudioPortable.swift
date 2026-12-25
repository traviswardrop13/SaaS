#if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
import Foundation

extension StudioManuscript {
    func source(_ index:Int,book:Bool)->String {
        guard pages.indices.contains(index) else { return "" }
        var i=index
        while !book && i>0 && pages[i].script=="=" { i-=1 }
        return pages[i].script
    }

    func usedCharacters(book:Bool)->Int {
        pages.indices.reduce(0) { $0 + source($1,book:book).utf16.count }
    }

    func overBudget(book:Bool)->Int? {
        var total=0
        for i in pages.indices {
            total+=source(i,book:book).utf16.count
            if total>16000 {return i}
        }
        return nil
    }

    /// The language defaults to still when the motion is omitted. Hidden
    /// actors require the motion argument and must keep it. Preserve every
    /// layer and rule, including their order and numbering.
    var compacted:Self {
        var value=self
        for i in pages.indices {
            let lines=pages[i].script.components(separatedBy:.newlines).compactMap { line -> String? in
                let text=line.trimmingCharacters(in:.whitespaces)
                if text.isEmpty { return nil }
                let pieces=text.split(whereSeparator:{ $0.isWhitespace })
                if pieces.count==7 && pieces.first=="put" && pieces.last=="still" {
                    return pieces.dropLast().joined(separator:" ")
                }
                return text
            }
            value.pages[i].script=lines.joined(separator:"\n")
        }
        return value
    }
}

/// Review-only exchange between the Mac, browser and iPhone workshops.
/// The portable document has no author, child, transaction, prompt, activity
/// ID, speech results or approval flags. Import always creates a fresh draft.
struct StudioPortable: Codable, Equatable {
    let kind, sound: String
    let length: Int
    let manuscript: StudioManuscript
    // A caption like “a jar of jam” cannot distinguish two valid targets.
    // Stock and older documents omit this field and keep their original shape.
    var wordPack: String?

    enum Failure: LocalizedError {
        case format, size, context, privacy, invalid, word(Int,String), scene(Int,String)
        var errorDescription: String? {
            switch self {
            case .format: return "Open a Sona project or a complete JSON reply. Extra fields and incomplete drafts cannot be imported."
            case .size: return "Choose a nonempty JSON file smaller than 128 KB."
            case .context: return "Choose the same type, sound and length you used when requesting this reply."
            case .privacy: return "Remove the profile name from the project before continuing."
            case .invalid: return "Check the title, choice labels, endings and scene instructions. A game needs at least two different boards."
            case let .word(i,word): return "Scene \(i) needs the word “\(word)” in its sentence."
            case let .scene(i,reason): return "Scene \(i). \(reason)"
            }
        }
    }

    static let limit = 128 * 1024

    var brief: StudioOriginalBrief {
        .init(kind:kind,sound:sound,length:length,idea:"Review this original project.")
    }

    private static func shape(_ value:Any?,keys:Set<String>)->[String:Any]? {
        guard let obj=value as? [String:Any], Set(obj.keys)==keys else {return nil}
        return obj
    }

    static func check(_ data:Data, replyTo:StudioOriginalBrief?, privateLabel:String) throws -> StudioActivity {
        guard !data.isEmpty, data.count<limit else {throw Failure.size}
        guard var text=String(data:data,encoding:.utf8)?.trimmingCharacters(in:.whitespacesAndNewlines) else {throw Failure.format}
        if text.hasPrefix("```") {
            let lines=text.components(separatedBy:"\n")
            guard lines.count>=3, ["```json","```"].contains(lines[0].lowercased().trimmingCharacters(in:.whitespacesAndNewlines)),
                  lines.last=="```" else {throw Failure.format}
            text=lines.dropFirst().dropLast().joined(separator:"\n")
        }
        let body=Data(text.utf8)
        guard let raw=try? JSONSerialization.jsonObject(with:body) else {throw Failure.format}
        let project:StudioPortable, value:Any?
        if let b=replyTo, let i=b.pageIndex {
            guard shape(raw,keys:["text","script"]) != nil,
                  let page=try? JSONDecoder().decode(StudioManuscript.Page.self,from:body),
                  let result=StudioOriginal.replacing(page,in:b) else {
                throw Failure.scene(i+1,"Paste a one-scene reply or switch to Whole project first.")
            }
            guard !result.containsProfile(privateLabel) else {throw Failure.privacy}
            if result.overBudget(book:b.kind=="book") != nil {
                throw Failure.scene(i+1,"Shorten this scene to keep the whole project within 16,000 characters.")
            }
            if let reason=StudioOriginal.scriptError(page.script,book:b.kind=="book") {
                throw Failure.scene(i+1,reason)
            }
            guard let item=StudioOriginal.compile(b,result),item.isOriginal,item.isValid else {
                throw Failure.scene(i+1,"Check the practice word and make sure the scene actually changed.")
            }
            return item
        }
        let fields: Set<String> = ["kind","sound","length","manuscript"]
        if let obj = shape(raw, keys: fields) ?? shape(raw, keys: fields.union(["wordPack"])) {
            guard let doc=try? JSONDecoder().decode(Self.self,from:body),
                  obj["wordPack"] == nil || doc.wordPack != nil else {throw Failure.format}
            project=doc
            value=obj["manuscript"]
        } else {
            if let obj=raw as? [String:Any],obj["manuscript"] != nil { throw Failure.format }
            guard let b=replyTo else {throw Failure.context}
            guard let m=try? JSONDecoder().decode(StudioManuscript.self,from:body) else {throw Failure.format}
            project=Self(kind:b.kind,sound:b.sound,length:b.length,manuscript:m)
            value=raw
        }
        guard let m=shape(value,keys:["title","left","right","pages"]),
              let rawPages=m["pages"] as? [Any],rawPages.count<=10,
              rawPages.allSatisfy({shape($0,keys:["text","script"]) != nil}) else {throw Failure.format}
        var b=project.brief
        let draft=project.manuscript
        if let replyTo {
            guard b.kind == replyTo.kind, b.sound == replyTo.sound, b.length == replyTo.length else { throw Failure.context }
            b.localSet = replyTo.localSet
        }
        if let pack = project.wordPack {
            guard b.length == 4,
                  let index = StudioWordRotation.groups(b.sound).firstIndex(where: {
                      $0.map(\.word).joined(separator: "-") == pack
                  }),
                  replyTo == nil || b.localSet == index else { throw Failure.context }
            b.localSet = index
        } else if replyTo == nil, b.length == 4 {
            // A portable export contains no profile metadata. Match only a full,
            // locally authored sequence, then validate all scenes as usual.
            b.localSet = StudioWordRotation.groups(b.sound).firstIndex { group in
                draft.pages.count >= 4 && zip(group, draft.pages).allSatisfy {
                    StudioOriginal.hasReadingWord($0.0.word, in: $0.1.text)
                }
            } ?? 0
        }
        guard StudioOriginal.validate(b) else {throw Failure.context}
        let words=StudioOriginal.words(b)
        guard !words.isEmpty, words.count==draft.pages.count else {throw Failure.context}
        guard !draft.containsProfile(privateLabel) else {throw Failure.privacy}
        if let i=draft.overBudget(book:b.kind=="book") {
            throw Failure.scene(i+1,"This brings the total above 16,000 characters. Shorten an earlier scene or simplify the artwork.")
        }
        for (i,page) in draft.pages.enumerated() {
            if !page.text.lowercased().components(separatedBy:CharacterSet.letters.inverted).contains(words[i]) {
                throw Failure.word(i+1,words[i])
            }
            if i>0 && b.kind=="game" && page.script=="=" {continue}
            if let reason=StudioOriginal.scriptError(page.script,book:b.kind=="book") {
                throw Failure.scene(i+1,reason)
            }
        }
        guard let item=StudioOriginal.compile(b,draft), item.isOriginal, item.isValid else {throw Failure.invalid}
        return item
    }

    static func encode(_ item: StudioActivity, privateLabel:String) throws -> Data {
        guard let m=StudioOriginal.manuscript(item) else {throw Failure.invalid}
        guard !m.containsProfile(privateLabel) else {throw Failure.privacy}
        let encoder=JSONEncoder()
        encoder.outputFormatting=[.prettyPrinted,.sortedKeys,.withoutEscapingSlashes]
        let pack = StudioWordRotation.index(of: item) == 0 ? nil : item.steps.map(\.word).joined(separator: "-")
        let data=try encoder.encode(Self(kind:item.kind,sound:item.sound,length:item.steps.count,manuscript:m,wordPack:pack))
        guard data.count<limit else {throw Failure.size}
        return data
    }
}
#endif
