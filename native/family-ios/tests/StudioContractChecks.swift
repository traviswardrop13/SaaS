import Foundation

// Real server manifests must decode in the phone. For guided drafts even
// the page layouts and gameplay seeds should agree across JS engines.
@main enum StudioContractChecks {
    struct Row: Decodable {
        let brief: StudioBrief
        let activity: StudioActivity
        let source: String
    }
    static func main() throws {
        let decoder = JSONDecoder()
        let rows = try decoder.decode([Row].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
        var guideCount = 0, providerCount = 0, books = 0
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let file = URL(fileURLWithPath: CommandLine.arguments[2])
        var returned = [StudioActivity]()
        for (index,row) in rows.enumerated() {
            let brief = row.brief, result = row.activity
            let context = "row \(index) \(brief.sound) \(brief.play) \(row.source)"
            guard brief.hasValidDesign, brief.matchesRoute(result), result.isValid,
                  result.sound == brief.sound, result.interests == brief.interests, result.steps.count == brief.length else {
                throw Failure(message: "Phone refused server payload \(context)")
            }
            if brief.kind == "book" {
                let a = result.reading(alternate:false), b = result.reading(alternate:true)
                guard a.isValid && b.isValid, a.steps.last != b.steps.last, a.steps.map(\.word) == b.steps.map(\.word) else {
                    throw Failure(message: "Bad fork \(context)")
                }
                books += 1
            }
            if row.source == "guided" {
                let local = StudioSamples.make(brief)
                guard local.isValid, local.steps == result.steps, local.design == result.design,
                      local.fork == result.fork, local.levels == result.levels, local.title == result.title,
                      local.world == result.world, local.buddy == result.buddy else {
                    throw Failure(message: "Different guided plans \(context) \(local.title) / \(result.title)")
                }
                returned.append(local)
                guideCount += 1
            } else {
                guard row.source == "ai" else { throw Failure(message:"Unknown source \(context)") }
                returned.append(result)
                providerCount += 1
            }
        }
        try encoder.encode(returned).write(to:file)
        print("PASS \(guideCount) identical guided plans, \(providerCount) mock author responses, \(books) books with both paths.")
    }
    struct Failure: Error { let message: String }
}
