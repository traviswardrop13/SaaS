import Foundation
@main enum Checks {
 static func main() {
   let defaults = StudioBrief(kind:"game", sound:"R", interests:[], tone:"adventure", length:6, play:"world", revision:0)
   let inferred = StudioParser.parse("A blue underwater rocket rescue with dinosaurs and a fox hero for the R sound.", previous:nil, catalog:.shared, defaults:defaults)
   precondition(inferred.play=="world" && inferred.design?.palette=="lagoon" && inferred.design?.vehicle=="rocket" && inferred.design?.hero=="fox" && inferred.design?.mission=="rescue")
   let original = StudioMaker().applying(to:inferred)
   precondition(original==inferred)
   var count=0
   for mode in StudioMaker.modes {
     for palette in StudioMaker.palettes {
       for vehicle in StudioMaker.vehicles {
         for hero in StudioMaker.heroes {
           let controls=StudioMaker(mode:mode,sound:"SH",length:4,tone:"calm",vehicle:vehicle,palette:palette,difficulty:"tricky",mission:"deliver",hero:hero,removed:["foxes"])
           let b=controls.applying(to:inferred)
           precondition(b.hasValidDesign && b.sound=="SH" && b.tone=="calm" && b.length==4 && !b.interests.contains("foxes"))
           if StudioDesign.modes.contains(mode) {
              precondition(b.design?.vehicle==vehicle && b.design?.palette==palette && b.design?.hero==hero && b.design?.mission=="deliver" && b.design?.difficulty=="tricky")
           } else {
              precondition(b.design==nil)
           }
           count+=1
         }
       }
     }
     let plan = StudioMaker(mode:mode).applying(to:inferred)
     let assembled = StudioSamples.make(plan)
     precondition(assembled.isValid && assembled.play==plan.play && assembled.design==plan.design,mode)
     let seed = StudioMaker.seed(assembled,sound:"S")
     let change = StudioParser.parse("Make it shorter", previous:seed, catalog:.shared, defaults:defaults)
     precondition(change.length==4 && change.sound=="S" && change.interests==assembled.interests && change.design==assembled.design)
     let result = StudioSamples.make(change)
     precondition(result.isValid && result.id != assembled.id)
   }
   print("PASS \(count) configurations, nine remix modes, revisions, source preservation.")
 }
}
