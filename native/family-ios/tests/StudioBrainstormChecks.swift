import Foundation

@main enum StudioBrainstormChecks {
    static func main() {
        let empty = StudioBrief(kind:"game",sound:"R",interests:[],tone:"calm",length:4,play:"world",revision:0)
        var count = 0
        for theme in StudioCatalog.shared.interests {
            var b = empty; b.interests=[theme.tag]; b.design=StudioDesign()
            b.engines=["sail"]; b.rules=StudioRules(goal:2,reward:"shell",obstacle:"none")
            let seed = StudioSamples.make(b)
            for i in 0..<6 {
                let plan = StudioPlanSuggestion.fallback(b,round:i)!
                let tuned = plan.applying(to:b)!
                precondition(tuned.sound == b.sound && tuned.length == b.length && tuned.tone == b.tone)
                precondition(tuned.engines?.first == "sail" && tuned.engines?.count == b.length)
                precondition(tuned.rules == b.rules && tuned.hasValidDesign)
                let generated=StudioSamples.make(tuned)
                precondition(seed.isValid && generated.isValid && tuned.matchesRoute(generated))
                count += 1
            }
        }
        var b=empty
        b.interests=["dinosaurs"]; b.design=StudioDesign()
        var bad = StudioPlanSuggestion.fallback(b,round:1)!
        bad.ideas=["My child lives in..."]
        precondition(bad.applying(to:b)==nil)
        bad=StudioPlanSuggestion.fallback(b,round:0)!
        bad.hero="borrowed"
        precondition(bad.applying(to:b)==nil)
        bad=StudioPlanSuggestion.fallback(b,round:0)!
        bad.games=["dig","print raw data"]
        precondition(bad.applying(to:b)==nil)
        print("PASS \(count) safe route suggestions, fixed practice targets, adult pins and invalid option rejection")
    }
}
