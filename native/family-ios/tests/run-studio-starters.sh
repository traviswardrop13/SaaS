#!/bin/bash
# Check the original example prompts as typed input to the offline builder.
set -euo pipefail
cd "$(dirname "$0")/.."
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cp SonaNativePreview/Content/{StudioCatalog.json,StudioScript.txt,StudioOriginal.txt,StudioImagine.txt,StudioBrief.txt} "$scratch/"
cat > "$scratch/StudioStarterChecks.swift" <<'SWIFT'
import Foundation

@main enum StudioStarterChecks {
    static func main() async throws {
        let sounds = StudioCatalog.shared.words.keys.sorted()
        precondition(sounds.count == 18)
        precondition(StudioCatalogIdeas.starters(kind: "unknown", sound: "R").isEmpty)
        for kind in ["game", "book"] {
            for unsupported in ["", "X", "THV", "R and L"] {
                precondition(StudioCatalogIdeas.starters(kind: kind, sound: unsupported).isEmpty)
            }
            for sound in sounds {
                let builder = StudioImagineAccess(sounds: [sound], books: [sound], profileLabel: "Avery")
                let prompts = StudioCatalogIdeas.starters(kind: kind, sound: sound)
                let suggestions = StudioCatalogIdeas.suggestions(kind: kind, sound: sound)
                precondition(suggestions.map(\.prompt) == prompts)
                precondition(suggestions.allSatisfy { !$0.title.isEmpty })
                precondition(Set(suggestions.map(\.title)).count == prompts.count)
                precondition(prompts.count == 4 && Set(prompts).count == 4)
                let expected = kind == "game"
                    ? [("trex", "volcano", "race"), ("robot", "space", "rescue"),
                       ("whale", "ocean", "rescue"), ("dragon", "castle", "rescue")]
                    : [("puppy", "forest", "mystery"), ("unicorn", "castle", "party"),
                       ("turtle", "ocean", "rescue"), ("robot", "space", "race")]
                let moves = [["swipe"], ["tap", "drag"], ["tap"], ["drag"]]
                for (index, prompt) in prompts.enumerated() {
                    precondition((45...68).contains(prompt.count), prompt)
                    precondition(prompt.contains(kind == "game" ? "for \(sound)." : "for \(sound) about "), prompt)
                    let brief = StudioOriginalBrief(kind: kind, sound: sound, length: 4, idea: prompt)
                    let draft: StudioImagineDraft
                    do {
                        draft = try await builder.build(brief, prior: nil)
                    } catch {
                        fatalError("Offline starter failed for \(prompt) \(error)")
                    }
                    let item = draft.item
                    precondition(item.isValid && item.kind == kind && item.sound == sound && item.steps.count == 4, prompt)
                    let plan = try JSONSerialization.jsonObject(with: Data(draft.plan.utf8)) as! [String: Any]
                    let (hero, setting, plot) = expected[index]
                    precondition(plan["hero"] as? String == hero && plan["setting"] as? String == setting &&
                                 plan["plot"] as? String == plot, "\(prompt) produced \(draft.plan)")
                    if kind == "game" {
                        precondition(Set(plan["actions"] as! [String]) == Set(moves[index]), prompt)
                        precondition(item.steps.allSatisfy { StudioOriginal.isSolvable($0.script ?? "") }, prompt)
                    } else {
                        precondition(item.fork?.alternate.count == 2, prompt)
                    }
                }
            }
            print("PASS", sounds.count * 4, kind, "starters across", sounds.count, "sounds")
        }
    }
}
SWIFT
read -r -a conditions <<< "$(sed -n 's/^SWIFT_ACTIVE_COMPILATION_CONDITIONS = $(inherited) //p' Release.xcconfig)"
flags=()
for condition in "${conditions[@]}"; do flags+=("-D$condition"); done
swiftc "${flags[@]}" -swift-version 5 -Xfrontend -disable-sandbox -module-cache-path "$scratch/modules" \
    SonaNativePreview/Sources/{StudioCreatorProof,StudioModels,StudioPortable,StudioImagine,StudioImagineModel,StudioLibrary,StudioOriginalEditorModel,StudioCatalogIdeas}.swift \
    tests/StudioSampleIdeas.swift "$scratch/StudioStarterChecks.swift" -o "$scratch/check"
"$scratch/check"
