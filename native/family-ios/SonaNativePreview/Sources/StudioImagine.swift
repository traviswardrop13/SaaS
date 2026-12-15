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

    struct Problem:LocalizedError {
        let message:String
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
        init() throws {
            guard Self.modules.count==3, let c=JSContext() else {throw Problem.resource}
            c.evaluateScript("var window={};")
            for source in Self.modules {
                c.evaluateScript(source)
                guard c.exception == nil else { throw Problem.resource }
            }
            guard let e=c.objectForKeyedSubscript("window")?.objectForKeyedSubscript("SonaImagine"),!e.isUndefined else {throw Problem.resource}
            let bank=try JSONSerialization.jsonObject(with:JSONEncoder().encode(StudioCatalog.shared))
            _=e.invokeMethod("configure",withArguments:[bank])
            guard c.exception==nil else {throw Problem.resource}
            context=c;editor=e
        }
        func call(_ operation:String,_ args:[Any])throws -> [String:Any] {
            guard let value=editor.invokeMethod(operation,withArguments:args),context.exception==nil,
                  let result=value.toDictionary() as? [String:Any] else {throw Problem.invalid}
            guard result["ok"] as? Bool == true else {
                throw Problem(message:result["note"] as? String ?? Problem.invalid.message)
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
    private func materialize(_ message:String,_ prior:String?,_ sound:String,_ modelPlan:String?) throws -> StudioImagineDraft {
        let engine=try Engine()
        let before:Any=try prior.map(decode) as Any? ?? NSNull()
        let result:[String:Any]
        if let modelPlan {
            result=try engine.call("render",[decode(modelPlan),before])
        }else{
            result=try engine.call("reply",[message,before,sound])
        }
        guard let plan=result["plan"] as? [String:Any],let summary=result["summary"] as? String,
              let note=result["note"] as? String,let project=result["project"] else {throw Problem.invalid}
        // The same checks as a portable import give this activity a new identity
        // and keep the review, private name, word and foreground sound boundaries.
        let bytes=try JSONSerialization.data(withJSONObject:project)
        let item=try StudioPortable.check(bytes,replyTo:nil,privateLabel:profileLabel)
        guard sounds.contains(item.sound),item.sound==sound,item.kind != "book" || books.contains(item.sound) else {throw Problem.unavailable}
        try Task.checkCancellation()
        return StudioImagineDraft(plan:try encode(plan),item:item,summary:summary,note:note)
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
        return try materialize(message,prior,chosen,modelPlan)
    }
}
#endif
