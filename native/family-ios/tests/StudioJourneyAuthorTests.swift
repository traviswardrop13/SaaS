import Foundation

@main private enum AuthorChecks {
    typealias A = StudioJourneyAuthor
    static let brief=StudioOriginalBrief(kind:"book",sound:"R",length:4,idea:"A stargazer hunts for the lost color of rain.")

    static func sample() -> A.Story {
        .init(title:"Moon Paint",left:"Paint a rainbow",right:"Paint music",
              coat:.teal,accent:.coral,crest:.ears,pages:[
                .init(text:"Pip the rabbit lost the sky's last color.",object:"Empty paint jar",light:.moonlight,place:.town,pose:.wonder),
                .init(text:"A little rocket brought two magic paints.",object:"Little red rocket",light:.aurora,place:.space,pose:.leap),
                .init(text:"Pip painted a ring of sunshine.",object:"Yellow ring",light:.noon,place:.hills,pose:.wave),
                .init(text:"Pink rain made the flowers dance!",object:"Pink flower",light:.sunset,place:.woods,pose:.laugh),
                .init(text:"Pip drew a bell and heard it ring.",object:"Gold bell",light:.dawn,place:.sky,pose:.leap),
                .init(text:"The rain played a soft lullaby.",object:"Blue note",light:.moonlight,place:.ocean,pose:.snooze)
              ])
    }

    static func drawing(_ phase:Int=0)->A.Art {
        let props:[A.Art.Prop]=(0..<6).map { index in
            let range=3+(phase+index)%4
            var layers=[A.Art.Layer]()
            for k in 0..<range {
                let shapes=A.Shape.allCases, dyes=A.Dye.allCases
                let size=1+(index+k+phase)%9
                let box=[1+(index+phase)%9,1+(k+phase)%9,size,10-size]
                layers.append(.init(shape:shapes[(phase+index+k)%shapes.count],
                                    color:dyes[(phase+index+k)%dyes.count],box:box))
            }
            return .init(layers:layers)
        }
        return A.Art(props:props)
    }

    static func check(_ b:StudioOriginalBrief, _ story: A.Story, _ art:A.Art) async throws {
        let words=StudioOriginal.words(b)
        var calls=[String]()
        let result=try await A.build(b,write:{ text in
            calls.append("write")
            let json=try JSONSerialization.jsonObject(with:Data(text.utf8)) as! [String:Any]
            precondition(Set(json.keys)==Set(["idea","exactWordsInOrder"]))
            precondition((json["exactWordsInOrder"] as? [String])==words)
            return story
        },illustrate:{ text in
            calls.append("art")
            let objects=try JSONDecoder().decode([String].self,from:Data(text.utf8))
            precondition(objects==story.pages.map(\.object))
            return art
        },review:{ text in
            calls.append("review")
            precondition(text.contains(story.pages.last!.text))
            return "SAFE\n"
        })
        precondition(calls==["write","review","art"])
        let steps=result.steps+result.fork!.alternate
        precondition(result.isValid && result.isOriginal && steps.map(\.word)==words)
        precondition(Set(steps.compactMap(\.script)).count==6)
        precondition(result.reading(alternate:true).steps.last?.text==story.pages.last?.text)
        let read=try JSONDecoder().decode(StudioActivity.self,from:JSONEncoder().encode(result))
        precondition(read==result && StudioOriginal.read(read))
        for step in steps {
            let state=StudioOriginal.start(step.script!,book:true)!
            precondition(state.actors.first { $0.id=="hero" }!.art!.count>=14)
            precondition(state.actors.first { $0.id=="prop" }!.art!.count>=3)
            precondition(StudioOriginal.events(step.script!,state:state).isEmpty)
            precondition(step.script!.count<=3200)
        }
    }

    static func invalid(_ expected:A.Problem,_ b:StudioOriginalBrief=brief,
                        _ story:A.Story=sample(),_ art:A.Art=drawing(),_ verdict:String="SAFE") async throws {
        do {
            _ = try await A.build(b,write:{ _ in
                precondition(expected != .request)
                return story
            },illustrate:{ _ in
                precondition(expected == .picture)
                return art
            },review:{ _ in
                precondition(expected == .review || expected == .picture)
                return verdict
            })
            fatalError("Accepted invalid fixture")
        } catch let problem as A.Problem {
            precondition(problem == expected)
        }
    }

    static func main() async throws {
        #if canImport(FoundationModels)
        if #available(macOS 26.0,*) {
            _ = try A.writerSchema()
            _ = try A.artSchema()
            print("PASS Apple writer and illustration schemas")
        }
        #endif
        if !StudioJourneyAuthor.available {
            do { _ = try await StudioJourneyAuthor.makeBook(brief); fatalError() }
            catch StudioJourneyAuthor.Problem.unavailable { print("PASS unavailable model fails closed") }
        }
        try await check(brief,sample(),drawing())
        for (i,sound) in StudioCatalog.shared.words.keys.sorted().enumerated() {
            var b=brief
            b.sound=sound
            var s=sample()
            s.crest=A.Crest.allCases[i%A.Crest.allCases.count]
            let marks=["A","B","C","D","E","F"]
            for (j,word) in StudioOriginal.words(b).enumerated() {
                s.pages[j].text="Test "+marks[j]+" for "+word+"."
                s.pages[j].light=A.Light.allCases[(i+j)%A.Light.allCases.count]
                s.pages[j].place=A.Place.allCases[(i+j)%A.Place.allCases.count]
                s.pages[j].pose=A.Pose.allCases[(i+j)%A.Pose.allCases.count]
            }
            try await check(b,s,drawing(i))
        }
        print("PASS fictional book and all 18 sound sets, six scenes, both paths, all scene and geometry options")
        var problem=brief
        problem.kind="game"
        try await invalid(.request,problem)
        problem=brief
        problem.length=6
        try await invalid(.request,problem)
        problem=brief
        problem.idea="Find my password"
        try await invalid(.request,problem)
        var broken=sample()
        broken.pages[5].text="Look for the colors."
        try await invalid(.story,brief,broken)
        var attempts=0
        _=try await A.build(brief,write:{ text in
            attempts+=1
            if attempts==2 {
                precondition(text.contains("6 needs rain") && !text.contains("Look for the colors"))
                return sample()
            }
            return broken
        },illustrate:{ _ in drawing() },review:{_ in "SAFE"})
        precondition(attempts==2)
        broken=sample()
        broken.pages[4].text="My secret ring."
        try await invalid(.story,brief,broken)
        broken=sample()
        broken.pages[4].object="play\nnetwork"
        try await invalid(.story,brief,broken)
        for verdict in ["REJECT","", "SAFE but", "safe"] {
            try await invalid(.review,brief,sample(),drawing(),verdict)
        }
        var layers=drawing().props
        layers[0] = .init(layers:Array(repeating:.init(shape:.oval,color:.plum,box:[1,2,3,-7]),count:3))
        try await invalid(.picture,brief,sample(),A.Art(props:layers))
        try await invalid(.picture,brief,sample(),A.Art(props:[]))
        let canceled=Task {
            try await A.build(brief,write:{ _ in
                withUnsafeCurrentTask { $0?.cancel() }
                return sample()
            },illustrate:{_ in fatalError()},review:{_ in fatalError()})
        }
        do { _=try await canceled.value;fatalError() } catch is CancellationError {}
        print("PASS bounded single rewrite, private input, unsafe alternate, reviewer, shape and cancellation failures")
    }
}
