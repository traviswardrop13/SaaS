#if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
import Foundation
import JavaScriptCore

/// Sessions are scratch space for the adult. Undo and redo hold designs and checked
/// projects only. The supplied direction and any model conversation are discarded.
struct StudioImagineDraft: Identifiable {
    let plan: String
    let item: StudioActivity
    let summary, note: String
    var id:String {item.id}
}

struct StudioImagineHistory {
    private(set) var versions = [StudioImagineDraft]()
    private var future = [StudioImagineDraft]()
    var current: StudioImagineDraft? { versions.last }
    var canRedo: Bool { !future.isEmpty }
    mutating func commit(_ draft:StudioImagineDraft) {
        future=[]
        versions=Array(versions.suffix(7))+[draft]
    }
    mutating func undo() {
        guard versions.count>1 else {return}
        future.append(versions.removeLast())
    }
    mutating func redo() {
        if let draft=future.popLast() {versions.append(draft)}
    }
    mutating func reset(){ self=Self() }
}

struct StudioImagineAccess {
    let sounds, books:[String]
    let profileLabel:String
    var saved: [StudioActivity] = []
    var assignedWords: [String] = []

    struct Problem:LocalizedError {
        let message:String
        var needsTheme = false
        var errorDescription:String? {message}
        static let resource=Self(message:"The editor could not load. Close it and try again.")
        static let profile=Self(message:"Use made-up characters and leave out the profile name.")
        static let unavailable=Self(message:"Choose one of this profile’s available sounds for this activity.")
        static let invalid=Self(message:"The new scenes could not be checked. Try a shorter idea.")
    }

    private struct Engine {
        let context:JSContext
        let editor:JSValue
        static let modules=["StudioScript","StudioOriginal","StudioImagine"].compactMap {name -> String? in
            guard let file=Bundle.main.url(forResource:name,withExtension:"txt",subdirectory:"Content") ??
                    Bundle.main.url(forResource:name,withExtension:"txt") else {return nil}
            return try? String(contentsOf:file,encoding:.utf8)
        }
        init(catalog: StudioCatalog = .shared) throws {
            guard Self.modules.count==3, let c=JSContext() else {throw Problem.resource}
            c.evaluateScript("var window={};")
            for source in Self.modules {
                c.evaluateScript(source)
                guard c.exception == nil else { throw Problem.resource }
            }
            guard let e=c.objectForKeyedSubscript("window")?.objectForKeyedSubscript("SonaImagine"),!e.isUndefined else {throw Problem.resource}
            let bank=try JSONSerialization.jsonObject(with:JSONEncoder().encode(catalog))
            _=e.invokeMethod("configure",withArguments:[bank])
            guard c.exception==nil else {throw Problem.resource}
            context=c;editor=e
        }
        func call(_ operation:String,_ args:[Any])throws -> [String:Any] {
            guard let value=editor.invokeMethod(operation,withArguments:args),context.exception==nil,
                  let result=value.toDictionary() as? [String:Any] else {throw Problem.invalid}
            guard result["ok"] as? Bool == true else {
                throw Problem(message:result["note"] as? String ?? Problem.invalid.message,
                              needsTheme:result["needsTheme"] as? Bool == true)
            }
            return result
        }
    }

    private func encode(_ obj:Any)throws->String{
        guard JSONSerialization.isValidJSONObject(obj),
              let str=String(data:try JSONSerialization.data(withJSONObject:obj,options:.sortedKeys),encoding:.utf8) else {throw Problem.invalid}
        return str
    }
    private func decode(_ raw:String)throws->[String:Any]{
        guard raw.utf8.count<2048,
              let p=try? JSONSerialization.jsonObject(with:Data(raw.utf8)) as? [String:Any] else {throw Problem.invalid}
        return p
    }
    private func checkedSound(_ message:String,_ sound:String)throws->String {
        let check=try Engine().call("preflight",[message,sound])
        guard let choice=check["sound"] as? String,sounds.contains(choice) else{throw Problem.unavailable}
        return choice
    }
    private func materialize(_ message:String,_ prior:String?,_ sound:String,_ modelPlan:String?,
                             kind: String? = nil, localSet: Int = 0) throws -> StudioImagineDraft {
        guard let catalog=StudioWordRotation.catalog(sound:sound, set:localSet) else {throw Problem.invalid}
        let engine=try Engine(catalog:catalog)
        let before:Any=try prior.map(decode) as Any? ?? NSNull()
        let result:[String:Any]
        if let modelPlan {
            result=try engine.call("render",[decode(modelPlan),before])
        } else if let kind {
            // A story prompt may contain action words like "tap". In the
            // composer the parent's format picker takes precedence.
            let hints: [String:String] = prior == nil ? StudioImagineModel.assist(message, kind: kind) : [:]
            let parsed = try engine.call("interpret", [message, before, sound, hints])
            guard var plan = parsed["plan"] as? [String:Any] else { throw Problem.invalid }
            plan["kind"] = kind
            result = try engine.call("render", [plan, before])
        }else{
            result=try engine.call("reply",[message,before,sound])
        }
        guard let plan=result["plan"] as? [String:Any],let summary=result["summary"] as? String,
              let note=result["note"] as? String,let project=result["project"] else {throw Problem.invalid}
        // The same checks as a portable import give this activity a new identity
        // and keep the review, private name, word and foreground sound boundaries.
        let bytes=try JSONSerialization.data(withJSONObject:project)
        let check=StudioOriginalBrief(localSet:localSet, kind:kind ?? (plan["kind"] as? String ?? ""),
                                      sound:sound,length:4,idea:"Verify the local draft.")
        let item=try StudioPortable.check(bytes,replyTo:check,privateLabel:profileLabel)
        guard sounds.contains(item.sound),item.sound==sound,item.kind != "book" || books.contains(item.sound) else {throw Problem.unavailable}
        try Task.checkCancellation()
        return StudioImagineDraft(plan:try encode(plan),item:item,summary:summary,note:note)
    }

    static func supports(_ brief: StudioOriginalBrief, prior: String?) -> Bool {
        brief.length == 4 && brief.pageIndex == nil && (brief.previous == nil) == (prior == nil)
    }

    /// A stored plan is untrusted, even if the shelf item itself is valid.
    /// The renderer accepts only the eleven fixed design properties. Check
    /// both story paths or all game rounds, then keep its canonical design.
    func checkedPlan(_ candidate: String?, for item: StudioActivity) -> String? {
        guard let candidate, item.isOriginal, item.steps.count == 4,
              let rendered = try? materialize("", nil, item.sound, candidate, localSet: StudioWordRotation.index(of: item)),
              let manuscript = StudioOriginal.manuscript(rendered.item) else { return nil }
        let brief = StudioOriginalBrief(localSet:StudioWordRotation.index(of: item), kind:item.kind, sound:item.sound, length:4, idea:"Create an original adventure.")
        guard rendered.item.kind == item.kind, StudioOriginal.compile(brief, manuscript, id:item.id) == item else { return nil }
        return rendered.plan
    }

    /// Explicit offline route for the same request as the regular editor.
    /// Never send a request, replace the practice sound or silently discard
    /// edits to a project that did not come from this builder.
    func build(_ brief: StudioOriginalBrief, prior: String?, fallbackTheme: String? = nil) async throws -> StudioImagineDraft {
        try Task.checkCancellation()
        guard Self.supports(brief, prior: prior), StudioOriginal.validate(brief) else { throw Problem.invalid }
        guard !StudioManuscript.mentions(profileLabel, in: brief.idea),
              brief.previous?.containsProfile(profileLabel) != true else { throw Problem.profile }
        let selected = try checkedSound(brief.idea, brief.sound)
        guard selected == brief.sound else { throw Problem.unavailable }
        let result: StudioImagineDraft
        do {
            result = try materialize(brief.idea, prior, selected, nil, kind: brief.kind, localSet: brief.localSet)
        } catch let error as Problem where error.needsTheme && prior == nil {
            // Only an unchanged catalog starting point has a fallback theme
            // selected in the confirmation sheet. Never retry a failed safety
            // check, a revision, an online request or the parent's own prompt.
            guard let fallbackTheme else { throw error }
            let themed = brief.idea + " " + fallbackTheme
            guard !StudioManuscript.mentions(profileLabel, in:themed) else { throw Problem.profile }
            result = try materialize(themed, nil, selected, nil, kind: brief.kind, localSet: brief.localSet)
        }
        guard result.item.kind == brief.kind else { throw Problem.invalid }
        if let previous = brief.previous, StudioOriginal.manuscript(result.item) == previous {
            throw Problem(message: "That didn’t change the draft. Try another character, setting or move.")
        }
        return result
    }

    func create(_ text:String,prior:String?,sound:String,useModel:Bool) async throws -> StudioImagineDraft {
        try Task.checkCancellation()
        let message=text.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !StudioManuscript.mentions(profileLabel,in:message) else {throw Problem.profile}
        let chosen=try checkedSound(message,sound)
        var modelPlan:String?
        if useModel {
            var selected:String?
            if let prior {
                var p=try decode(prior)
                p["sound"]=chosen
                selected=try encode(p)
            }
            modelPlan=try await StudioImagineModel.revise(message,planJSON:selected,sound:chosen)
        }
        try Task.checkCancellation()
        let localSet = StudioWordRotation.next(sound:chosen, saved:saved, assignedWords:assignedWords, privateLabel:profileLabel)
        return try materialize(message,prior,chosen,modelPlan,localSet:localSet)
    }
}
#endif
