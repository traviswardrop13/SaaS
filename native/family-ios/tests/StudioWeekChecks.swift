import Foundation

@main enum WeekChecks {
    static func main() throws {
        let sample="""
        {"format":"sona-review-week-v1","plans":[{"kind":"game","play":"world","sound":"R","interests":["dinosaurs","space"],"tone":"calm","length":6,"revision":0,"design":{"hero":"dino","vehicle":"rover","mission":"explore","difficulty":"regular","palette":"mint"},"engines":["dig","cook","sail"],"rules":{"reward":"egg","goal":3}},{"kind":"book","play":"find","tone":"adventure","length":4,"sound":"L","interests":["cats"],"revision":2}]}
        """
        let original=Data(sample.utf8)
        let valid=try ReviewWeek.decode(original)
        precondition(valid.count==2 && valid[0].activity.route.prefix(3)==["dig","cook","sail"])
        precondition(valid[1].activity.fork != nil && valid[1].activity.sound=="L")
        func reject(_ data:Data) {
            do { _=try ReviewWeek.decode(data); fatalError("Invalid sample entered workshop") } catch {}
        }
        for (key,value) in [
            ("review-week-v1","review-week-v2"),("\"plans\":","\"family\":\"name\",\"plans\":"),
            ("\"cats\"","\"unknown\""),("\"dinosaurs\"","\"space\""),
            ("\"revision\":0","\"revision\":777"),("\"calm\"","\"weird\""),("\"dino\"","\"__proto__\""),
            ("\"dig\"","\"../play\""),("\"egg\"","\"empty\""),("\"sail\"","\"book\""),
            ("\"goal\":3","\"goal\":6"),("\"length\":4","\"length\":5"),
            ("\"goal\":3","\"goal\":3,\"uri\":\"data:file\""),("\"R\"","\"file\""),
            ("\"revision\":2","\"revision\":2,\"message\":\"hello\""),
            ("\"L\"","\"customWord\"")
        ] {
            let edited=sample.replacingOccurrences(of:key,with:value)
            precondition(edited != sample)
            reject(Data(edited.utf8))
        }
        reject(Data(repeating:32,count:ReviewWeek.limit+1))
        reject(Data([0xff,0,23]))
        let json=try JSONSerialization.jsonObject(with:original) as! [String:Any]
        for n in [0,8,9] {
            var more=json
            more["plans"]=Array(repeating:(json["plans"] as! [Any])[0],count:n)
            let bytes=try JSONSerialization.data(withJSONObject:more)
            if n==8 {
                let rows=try ReviewWeek.decode(bytes)
                precondition(rows.count==8 && Set(rows.map(\.id)).count==8)
            } else {reject(bytes)}
        }
        for path in CommandLine.arguments.dropFirst() {
            let batch=try ReviewWeek.open(URL(fileURLWithPath:path))
            precondition(batch.allSatisfy { $0.activity.isValid && $0.brief.matchesRoute($0.activity) })
            print(URL(fileURLWithPath:path).lastPathComponent,batch.map { $0.activity.title })
        }
        print("PASS local week import, branches, ordered stops, duplicate identities, bounds and rejection of unexpected data.")
    }
}
