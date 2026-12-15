#if os(macOS)
import Foundation

/// The offline dashboard can export the settings for a fictional shelf.
/// The Mac rebuilds each game locally. No remote draft, identifier, name,
/// caption, practice credit or media path is accepted from a file.
enum ReviewWeek {
    static let limit=24*1024
    struct Item:Identifiable {
        let brief:StudioBrief
        let activity:StudioActivity
        var id:String { activity.id }
    }
    private struct Packet:Codable {
        let format:String
        let plans:[StudioBrief]
    }
    enum Problem:Error { case unsupported }

    static func open(_ url:URL) throws -> [Item] {
        guard url.isFileURL, url.pathExtension.lowercased()=="json" else {throw Problem.unsupported}
        let info=try url.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey])
        guard info.isRegularFile==true, let size=info.fileSize, (1...limit).contains(size) else {throw Problem.unsupported}
        let file=try FileHandle(forReadingFrom:url)
        defer {try? file.close()}
        guard let bytes=try file.read(upToCount:limit+1), bytes.count==size else {throw Problem.unsupported}
        return try decode(bytes)
    }

    static func decode(_ data:Data) throws -> [Item] {
        guard data.count<=limit else {throw Problem.unsupported}
        let packet=try JSONDecoder().decode(Packet.self,from:data)
        guard packet.format=="sona-review-week-v1", (1...8).contains(packet.plans.count) else {throw Problem.unsupported}
        // Codable normally ignores unknown fields. Reject even nested extra fields.
        let roundTrip=try JSONEncoder().encode(packet)
        let json=try JSONSerialization.jsonObject(with:data) as? NSDictionary
        guard let json, json.isEqual(try JSONSerialization.jsonObject(with:roundTrip)) else {throw Problem.unsupported}
        let bank=StudioCatalog.shared
        let topics=Set(bank.interests.map(\.tag))
        return try packet.plans.map { plan in
            guard bank.words[plan.sound] != nil, ["game","book"].contains(plan.kind), ["adventure","calm","silly"].contains(plan.tone),
                  [4,6].contains(plan.length), (0...99).contains(plan.revision), plan.hasValidDesign,
                  (1...5).contains(plan.interests.count), Set(plan.interests).count==plan.interests.count,
                  topics.isSuperset(of:plan.interests) else {throw Problem.unsupported}
            let result=StudioSamples.make(plan)
            guard result.isValid, result.steps.count==plan.length, result.interests==plan.interests,
                  result.sound==plan.sound, plan.matchesRoute(result) else {throw Problem.unsupported}
            return Item(brief:plan,activity:result)
        }
    }
}
#endif
