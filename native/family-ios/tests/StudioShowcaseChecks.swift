import Foundation

/// Replay the real geometry hit tests in points for every enabled action
/// from the game graph. This is not an OS event or a test on hardware.
@main enum StudioShowcaseChecks {
    struct Snapshot:Decodable {
        let id:String
        let page,index:Int
        let state:StudioOriginal.State
        let moves:[StudioOriginal.Event]
    }
    static func main() throws {
        let input=URL(fileURLWithPath:CommandLine.arguments[1])
        let states=try JSONDecoder().decode([Snapshot].self,from:Data(contentsOf:input))
        var hits=0, failures=Set<String>()
        for row in states {
            for width:CGFloat in [286,390,500] {
                let area=StudioScriptGeometry(bounds:CGSize(width:width,height:width/1.34))
                let pieces=row.state.actors
                let ids=Set(row.moves.map(\.id))
                for move in row.moves {
                    let label="\(row.id) page \(row.page) width \(Int(width)) \(move.type) \(move.id) \(move.target)"
                    let piece=pieces.first { $0.id==move.id }!
                    let from=area.center(piece)
                    guard area.nearest(from,in:pieces,ids:ids)?.id==move.id else {
                        failures.insert(label+" · blocked origin")
                        continue
                    }
                    if move.type=="tap" {hits+=1; continue}
                    if move.type=="drop" {
                        let to=area.center(pieces.first {$0.id==move.target}!)
                        if hypot(from.x-to.x,from.y-to.y)>=14 &&
                            area.motion(move.id,from:from,to:to,state:row.state,actions:row.moves)==move {
                            hits+=1
                        } else { failures.insert(label+" · blocked destination") }
                        continue
                    }
                    var feasible=false
                    let dx:CGFloat=move.target=="left" ? -1 : move.target=="right" ? 1 : 0
                    let dy:CGFloat=move.target=="up" ? -1 : move.target=="down" ? 1 : 0
                    for d:CGFloat in [32,44,55,75,90] {
                        // A swipe can start in the inner half of the target.
                        for shift:CGFloat in [0,10,18] {
                            let start=CGPoint(x:from.x-dx*shift,y:from.y-dy*shift)
                            let to=CGPoint(x:start.x+dx*d,y:start.y+dy*d)
                            if !CGRect(origin:.zero,size:area.bounds).insetBy(dx:1,dy:1).contains(to) {continue}
                            if area.nearest(start,in:pieces,ids:ids)?.id==move.id &&
                                area.motion(move.id,from:start,to:to,state:row.state,actions:row.moves)==move {
                                feasible=true;break
                            }
                        }
                        if feasible {break}
                    }
                    if feasible {hits+=1} else {failures.insert(label+" · swipe near edge")}
                }
            }
        }
        for problem in failures.sorted() {print("CHECK",problem)}
        print("Tested",states.count,"states and",hits,"reachable control placements across three widths.")
        if !failures.isEmpty {exit(1)}
    }
}
