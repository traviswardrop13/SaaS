#if DEBUG || SONA_STUDIO
import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// The planning step is optional and separate from drafting. It can propose a
/// companion, a related idea and games, never a sound, login or new cue.
struct StudioPlanSuggestion: Codable {
    var ideas: [String]
    var hero, mission, vehicle, palette: String
    var games: [String]
    private static let catalog = StudioCatalog.shared
    private static let heroes = Set(catalog.interests.map(\.buddy)).sorted()
    private static let vehicles = ["rocket","rover","sub","train","plane","boat"]
    private static let palettes = ["mint","berry","sunset","lagoon"]
    private static let missions = ["rescue","explore","deliver"]

    func applying(to base:StudioBrief) -> StudioBrief? {
        guard base.kind == "game", base.play == "world", [4,6].contains(base.length),
              !base.interests.isEmpty, base.hasValidDesign, !ideas.isEmpty, ideas.count <= 2,
              Self.heroes.contains(hero), Self.missions.contains(mission),
              Self.vehicles.contains(vehicle), Self.palettes.contains(palette),
              !games.isEmpty, games.count <= base.length, games.allSatisfy(StudioEngine.all.contains),
              ideas.allSatisfy({ tag in Self.catalog.interests.contains(where: { $0.tag == tag }) }) else { return nil }
        var updated = base
        var themes = Set<String>()
        updated.interests = Array((base.interests + ideas).filter { themes.insert($0).inserted }.prefix(5))
        var design = base.design ?? StudioDesign()
        if design.hero == "auto" { design.hero=hero }
        design.vehicle=vehicle
        design.mission=mission
        design.palette=palette
        updated.design=design
        var stages = base.engines ?? []
        let known = StudioSamples.make(base).route
        for engine in games + known + StudioEngine.all where stages.count < base.length && !stages.contains(engine) {
            stages.append(engine)
        }
        updated.engines=stages
        return updated.hasValidDesign ? updated : nil
    }

    // Related topics are intentional pairs. The existing protagonist remains
    // the star when the parent has chosen one. Each roll changes the route.
    static func fallback(_ base:StudioBrief,round:Int) -> Self? {
        guard let favorite=base.interests.first,
              let theme=catalog.interests.first(where:{$0.tag == favorite}),
              let design=base.design, base.hasValidDesign, round>=0 else { return nil }
        let roll = round % 100
        let extras:[String]
        let stages:[String]
        switch theme.world {
        case "sea","beach":
            extras=["pirates","dolphins","turtles","mermaids","fish","boats"]
            stages=["sail","fish","volley","pet","dig","trail","color","putt"]
        case "forest","jungle":
            extras=["camping","puppies","gardens","bees","butterflies","bunnies"]
            stages=["pet","farm","cook","dig","skate","bake","sail","find"]
        case "candy":
            extras=["baking","fruit","birthdays","pizza","ice cream","rainbows"]
            stages=["cook","bake","farm","band","hoops","pet","color","bowling"]
        case "space","sky":
            extras=["science","stars","space","lightning","robots","airplanes"]
            stages=["circuits","band","crane","putt","race","hoops","color","volley"]
        default:
            extras=["mountains","volcanoes","dinosaurs","trucks","skating","bears"]
            stages=["dig","crane","putt","skate","bowling","pet","race","build"]
        }
        let next = Array(extras.dropFirst(roll % extras.count))+extras
        let idea=next.first(where:{!base.interests.contains($0)}) ?? favorite
        let chosen=(0..<base.length).map { stages[(roll + $0) % stages.count] }
        return Self(ideas:[idea],hero:theme.buddy,mission:missions[roll%3],
                    vehicle:roll==0 ? design.vehicle : vehicles[roll%6],palette:palettes[roll%4],games:chosen)
    }

    /// Only enum-valued interests enter the planner, even locally. No prompt
    /// echo can become a caption or free-form text in an outbound request.
    static func suggest(_ brief:StudioBrief,round:Int,useAI:Bool) async -> (StudioBrief,Bool)? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0,macOS 26.0,*), useAI, StudioDirector.available,
           let suggestion = try? await brainstorm(brief,round:round),
           let result = suggestion.applying(to:brief) { return (result,true) }
        #endif
        guard !Task.isCancelled, let result=fallback(brief,round:round)?.applying(to:brief) else { return nil }
        return (result,false)
    }
}

#if canImport(FoundationModels)
@available(iOS 26.0,macOS 26.0,*)
private extension StudioPlanSuggestion {
    static func brainstorm(_ brief:StudioBrief,round:Int) async throws -> Self {
        typealias Schema = DynamicGenerationSchema
        let options = Schema(name:"Plan", properties:[
            .init(name:"ideas",schema:Schema(arrayOf:Schema(name:"Topic",anyOf:catalog.interests.map(\.tag)),
                                            minimumElements:1,maximumElements:2)),
            .init(name:"hero",schema:Schema(name:"Animal",anyOf:heroes)),
            .init(name:"mission",schema:Schema(name:"Mission",anyOf:missions)),
            .init(name:"vehicle",schema:Schema(name:"Ride",anyOf:vehicles)),
            .init(name:"palette",schema:Schema(name:"Colors",anyOf:palettes)),
            .init(name:"games",schema:Schema(arrayOf:Schema(name:"Game",anyOf:StudioEngine.all),
                                            minimumElements:brief.length,maximumElements:brief.length))
        ])
        let schema = try GenerationSchema(root:options,dependencies:[])
        let session = LanguageModelSession(model:SystemLanguageModel.default,instructions:"""
            Choose one or two related interests that complement the supplied themes. Plan an original,
            age-appropriate adventure with varied activities. Start with a playful setup, then connect
            games in a meaningful order that lets the animal hero complete one mission. No repetition.
            """)
        let prompt="Themes \(brief.interests.joined(separator:", ")). Mood \(brief.tone). Open with \(brief.engines ?? []). Variation \(round)."
        let result = try await session.respond(to:prompt,schema:schema,options:.init(maximumResponseTokens:450))
        return try JSONDecoder().decode(Self.self,from:Data(result.content.jsonString.utf8))
    }
}
#endif
#endif
