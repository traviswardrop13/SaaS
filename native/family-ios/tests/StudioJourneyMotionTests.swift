import AppKit

@main private enum MotionTests {
    static let script = """
    scene 154066 E38535
    put planet 🪐 75 20 22 still
    put hero 🐝 18 68 26 still
    put flag ⭐ 88 62 16 still
    draw hero oval FF0000 50 50 49 49
    var turn 0
    say Tap the bee!
    on tap hero if turn = 0 -> arc hero 68 50 22 600; spin planet -1 360; melody 140 60 64 67; set turn 1
    on tap hero if turn = 1 -> spring hero 40 74 420; shake flag 4 360; chord 300 60 64 67; set turn 2
    on tap hero if turn = 2 -> score 1; win
    """

    @MainActor static func main() throws {
        _ = NSApplication.shared
        let out = CommandLine.arguments.dropFirst().first.map { URL(fileURLWithPath:$0) }
        try checkCastNames()
        try checkAudio(out)
        try checkPositions()
        try checkDrawing(out)
        try checkScript(out)
    }

    @MainActor static func checkPositions() throws {
        let arc = StudioOriginal.Motion(id:"hero",kind:"arc",fromX:18,fromY:68,power:22,ms:600)
        let halfway = StudioScriptFlight.pose(arc, x:68, y:50, elapsed:0.3)
        precondition(halfway.point == CGPoint(x:43,y:37))
        let end = StudioScriptFlight.pose(arc,x:68,y:50,elapsed:1)
        precondition(end.point == CGPoint(x:68,y:50))
        let spring = StudioOriginal.Motion(id:"hero",kind:"spring",fromX:25,fromY:23,power:0,ms:710)
        precondition(StudioScriptFlight.pose(spring,x:27,y:46,elapsed:0.185).point.y > 46)
        let shake = StudioOriginal.Motion(id:"pond",kind:"shake",fromX:78,fromY:65,power:4,ms:300)
        precondition(StudioScriptFlight.pose(shake,x:78,y:65,elapsed:0.025).point.x > 80)
        let spin = StudioOriginal.Motion(id:"moon",kind:"spin",fromX:73,fromY:20,power:-1,ms:420)
        precondition(StudioScriptFlight.pose(spin,x:73,y:20,elapsed:0.21).degrees == -180)
        precondition(StudioScriptFlight.pose(spin,x:73,y:20,elapsed:0.42).degrees == -360)
        precondition(StudioScriptFlight([spring,spring]) == nil)
        for cue in [arc,spring,shake,spin] {
            for i in 0...200 {
                let p = StudioScriptFlight.pose(cue,x:99,y:1,elapsed:Double(i)*0.005)
                precondition((0...100).contains(p.point.x) && (0...100).contains(p.point.y))
            }
        }
        print("PASS 804 bounded trajectory samples, arc, spring, shake and rotation")
    }

    @MainActor static func checkAudio(_ out:URL?) throws {
        typealias Score = StudioOriginal.Music
        let chord = Score(kind:"chord",notes:[60,64,67],ms:360)
        let melody = Score(kind:"melody",notes:[60,64,67],ms:120)
        func render(_ score: Score) throws -> [Double] {
            guard let bytes = StudioScriptTone.wave(score) else { fatalError() }
            precondition(bytes.prefix(4)==Data("RIFF".utf8))
            precondition(bytes[8..<12]==Data("WAVE".utf8))
            precondition(bytes.count==44+2*(22050*360/1000))
            if let out { try bytes.write(to:out.appendingPathComponent(score.kind+".wav")) }
            var samples = [Double]()
            for i in stride(from:44,to:bytes.count,by:2) {
                samples.append(Double(Int16(bitPattern:UInt16(bytes[i]) | (UInt16(bytes[i+1]) << 8))))
            }
            precondition(samples.first==0 && samples.last==0)
            precondition(samples.allSatisfy { abs($0)<18_000 })
            return samples
        }
        func magnitude(_ samples:ArraySlice<Double>,_ hz:Double)->Double {
            var a=0.0, b=0.0
            for (i,value) in samples.enumerated() {
                let angle = 2 * Double.pi * hz * Double(i) / 22_050
                a += cos(angle)*value
                b += sin(angle)*value
            }
            return hypot(a,b)/Double(samples.count)
        }
        let harmony = try render(chord)
        let tune = try render(melody)
        let length=tune.count/3
        let keys=[261.626,329.628,391.995]
        for (index,hz) in keys.enumerated() {
            precondition(magnitude(harmony[...],hz)>950)
            let step=tune[index*length..<(index+1)*length]
            precondition(step.first==0 && step.last==0 && magnitude(step,hz)>4000)
            precondition(magnitude(step,keys[(index+1)%3])<500)
        }
        precondition(StudioScriptTone.wave(Score(kind:"melody",notes:[40],ms:90)) == nil)
        precondition(StudioScriptTone.wave(Score(kind:"melody",notes:[70],ms:241)) == nil)
        precondition(StudioScriptTone.wave(Score(kind:"chord",notes:[60,60],ms:300)) == nil)
        precondition(StudioScriptTone.wave(Score(kind:"chord",notes:[],ms:300)) == nil)
        precondition(StudioScriptTone.wave(Score(kind:"chord",notes:[70,71,72,73,74],ms:99)) == nil)
        precondition(StudioScriptTone.wave(Score(kind:"chord",notes:[70],ms:601)) == nil)
        print("PASS 3-note melody and chord spectral peaks, PCM edges and level, limits. No audio playback.")
    }

    @MainActor static func checkDrawing(_ out:URL?) throws {
        // Test an original in-memory sticker. No photos, assets or files are opened.
        let sticker = ImageRenderer(content:Color.cyan.frame(width:96,height:96))
        let png = NSBitmapImageRep(cgImage:sticker.cgImage!).representation(using:.png,properties:[:])!
        precondition(ScriptPortrait(png:Data("not an image".utf8),actorID:nil)==nil)
        precondition(ScriptPortrait(png:Data(count:4*1024*1024+1),actorID:nil)==nil)
        let state = StudioOriginal.start(script,book:false)!
        precondition(StudioScriptCasting.preferred(in:state)=="hero")
        precondition(StudioScriptCasting.preferred(in:state,actorID:"flag")=="flag")
        precondition(StudioScriptCasting.preferred(in:state,actorID:"missing")=="hero")
        precondition(state.icon("hero",drawing:"hero")=="your character")
        let geometry = StudioScriptGeometry(bounds:CGSize(width:400,height:400/1.34))
        let hero = state.actors.first { $0.id=="hero" }!
        let point = geometry.center(hero)
        for (id,image) in [("source",nil),("hero",png),("flag",png)] as [(String,Data?)] {
            let poster = StudioScriptPoster(source:script,book:false)
                .studioScriptDrawing(png:image,actorID:id)
                .frame(width:400).fixedSize(horizontal:false,vertical:true)
            let result = ImageRenderer(content:poster)
            result.scale=1
            let bitmap=NSBitmapImageRep(cgImage:result.cgImage!)
            let color=bitmap.colorAt(x:Int(point.x),y:Int(point.y))!.usingColorSpace(.sRGB)!
            if id=="hero" {
                precondition(color.greenComponent>color.redComponent+0.4 && color.blueComponent>color.redComponent+0.4)
            } else {
                precondition(color.redComponent>color.blueComponent+0.5)
            }
            if let out {
                try bitmap.representation(using:.png,properties:[:])!.write(to:out.appendingPathComponent(id+".png"))
            }
        }
        precondition(StudioOriginal.start(script,book:false)==state)
        print("PASS local artwork replaces one chosen actor and leaves the script and hit geometry untouched")
    }

    @MainActor static func checkScript(_ out:URL?) throws {
        let session = ScriptSession(source:script,book:false)
        let initial=session.frame!
        precondition(initial.motion==nil && initial.music==nil && session.hasMusic && session.hasAuthoredMotion)
        let move=StudioOriginal.Event(type:"tap",id:"hero",target:"")
        precondition(session.perform(move) && session.history.count==1)
        let before = session.frame!
        precondition(before.motion?.map(\.kind)==["arc","spin"])
        precondition(before.music?.notes==[60,64,67] && before.music?.kind=="melody")
        let bytes=try JSONEncoder().encode(before)
        let restored=try JSONDecoder().decode(StudioOriginal.State.self,from:bytes)
        precondition(StudioOriginal.events(script,state:restored)==[move])
        precondition(StudioOriginal.hint(script,state:restored)==move)
        precondition(session.perform(move) && session.frame?.music?.kind=="chord")
        precondition(session.frame?.motion?.map(\.kind)==["spring","shake"])
        session.undo()
        precondition(session.flight==nil && session.frame==before.settled)
        precondition(session.perform(move) && session.perform(move) && session.frame?.won==true)
        precondition(session.flight==nil && session.frame?.music==nil)
        session.restart()
        precondition(session.frame==initial && session.history.isEmpty)
        let free = """
        scene 154066 E38535
        put drum 🎁 20 66 25
        put moon 🌙 72 39 22
        say Play!
        on tap drum -> melody 120 60
        on tap moon -> spin moon 1 600; win
        """
        let band = ScriptSession(source:free,book:false)
        for _ in 0..<10 {
            precondition(band.perform(StudioOriginal.Event(type:"tap",id:"drum",target:"")))
        }
        precondition(band.history.isEmpty && band.frame?.music?.notes==[60])
        precondition(band.perform(StudioOriginal.Event(type:"tap",id:"moon",target:"")))
        precondition(band.history.count==1 && band.frame?.won==true)
        band.undo()
        precondition(band.frame==band.opening)
        print("PASS authored state readback, consecutive hints, undo, reset and repeated music with no spurious edits")
    }
}

import JavaScriptCore

private extension MotionTests {
    // Generate the actual layered cast so changes to its shapes are checked
    // against Swift's move names. Only the local drawing function runs.
    static func checkCastNames() throws {
        let directory = URL(fileURLWithPath:CommandLine.arguments[0]).deletingLastPathComponent()
        let js = JSContext()!
        js.evaluateScript("var window=this;")
        js.evaluateScript(try String(contentsOf:directory.appendingPathComponent("StudioImagine.txt"),encoding:.utf8))
        let subjects = ["astronaut":"astronaut", "mermaid":"mermaid", "fairy":"fairy",
                        "trex":"dinosaur", "triceratops":"triceratops", "treasure":"treasure chest",
                        "lightning":"lightning sprite"]
        let actor = js.objectForKeyedSubscript("SonaImagineArt")!
        func lines(_ subject:String,_ id:String,_ x:Int) -> [String] {
            actor.invokeMethod("draw",withArguments:[subject,id,x,50,30,"AB34EF"])!.toArray() as! [String]
        }
        for (key,name) in subjects {
            let hero = lines(key,"hero",20)
            let partner = lines(key=="trex" ? "triceratops":"trex","pal",80)
            let source = ["scene 123456 FEDCBA",hero[0],partner[0]]+Array(hero.dropFirst())+Array(partner.dropFirst())
            let rules = ["say Tap the character.", "on tap hero -> paint hero 1 ABCD12; win"]
            let script = (source+rules).joined(separator:"\n")
            let frame = StudioOriginal.start(script,book:false)!
            let tap = StudioOriginal.Event(type:"tap",id:"hero",target:"")
            let spoken = frame.name(tap)
            guard spoken=="Tap the "+name else {
                print("Wrong spoken move for",key,spoken)
                exit(1)
            }
            let updated = StudioOriginal.act(script,state:frame,event:tap)!
            precondition(updated.name(tap)==spoken && frame.icon("hero",drawing:"hero")=="your character")
            precondition(frame.number(frame.actors[0])==nil)
            let page = StudioOriginal.start(source.joined(separator:"\n"),book:true)!
            precondition(page.icon("hero")=="the "+name)
        }
        let fallback = StudioOriginal.start("scene FFFFFF 000000\nput hero 🚀 20 40 30 still\nput pal 🚀 80 40 30 still\ndraw hero rect FFF3F0 22 50 56 35",book:true)!
        precondition(fallback.icon("hero")=="🚀 1" && fallback.icon("pal")=="🚀 2")
        print("PASS spoken move, hint and picture names, distinct dinosaurs, recolors, drawings and duplicate emoji")
    }
}
