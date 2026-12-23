#if DEBUG || SONA_STUDIO
import SwiftUI

extension StudioActivity {
    var hasJourney: Bool {
        kind == "game" && StudioDesign.modes.contains(play)
    }

    func station(_ i: Int) -> (icon: String, name: String) {
        switch route[i] {
        case "script": return ("sparkles", "Chapter " + String(i+1))
        case "build": return ("hammer.fill", "Build")
        case "color": return ("paintpalette.fill", "Color")
        case "trail": return ("map.fill", "Trail")
        case "race": return ("flag.fill", "Race")
        case "match": return ("square.on.square.fill", "Match")
        case "sequence": return ("music.note.list", "Pattern")
        default: return (StudioEngine.icons[route[i]] ?? "star.fill", StudioEngine.names[route[i]] ?? "Find")
        }
    }

    var journeyTitle: String {
        switch play {
        case "color": return "My coloring book"
        case "build": return "My workshop"
        case "trail": return "My trail"
        case "race": return "My race"
        default:
            switch worldDesign.mission {
            case "deliver": return "Delivery day"
            case "rescue": return "Rescue team"
            default: return "My expedition"
            }
        }
    }
}

/// Shelf art and the larger stage at the top of a journey use the same
/// composition. The finished artwork lives on the child's own device.
struct StudioWorldScene: View {
    let activity: StudioActivity
    let index: Int
    let paints: StudioPaints
    let celebrating: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var entered = false

    var body: some View {
        let picture = activity.picture(at:index)
        let step = activity.steps[index]
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let size = min(w * 0.42, h * 0.75)
            let vehicleWidth = min(w * 0.62, h * 1.02)
            ZStack {
                Image("customize-" + step.world).resizable().scaledToFill()
                    .frame(width:w, height:h)
                LinearGradient(colors:[.clear, .clear, .black.opacity(0.23)], startPoint:.top, endPoint:.bottom)
                Ellipse().fill(Color.black.opacity(0.21)).blur(radius: 3)
                    .frame(width: size * 0.75, height: size * 0.10)
                    .position(x:w * 0.24, y:h * 0.89)
                NativeSetupArtworkImage(path: "/assets/crafted/buddy-" + activity.buddy +
                    (celebrating ? "-cheer.webp" : "-rest.webp"))
                    .frame(width:size, height:size).position(x:w * 0.24, y:h * 0.91 - size / 2)
                StudioVehicle(picture:picture, paints:paints[picture] ?? [:],
                              palette:activity.worldDesign.colors, filled:activity.play != "color" || (paints.isEmpty && !celebrating), decals:activity.decals)
                    .frame(width:vehicleWidth, height:vehicleWidth * 0.75)
                    .rotationEffect(.degrees(activity.play == "color" ? 6 : -5))
                    .shadow(color:.black.opacity(0.22), radius:5, y:6)
                    .scaleEffect(reduceMotion || entered ? 1 : 0.80)
                    .position(x:w * 0.68, y:h * 0.51)
                Text(step.item).font(.system(size:size * 0.24))
                    .frame(width:size * 0.37, height:size * 0.37)
                    .background(.white, in:Circle())
                    .overlay(Circle().strokeBorder(SonaPalette.yellow, lineWidth:2))
                    .shadow(color:.black.opacity(0.14), radius:3, y:2)
                    .position(x: w * 0.1 + size * 0.06, y: h * 0.19)
                if celebrating {
                    ForEach(0..<5, id:\.self) { n in
                        Image(systemName: "sparkle").font(.system(size:size * (n % 2 == 0 ? 0.19 : 0.12)))
                            .foregroundStyle(n % 2 == 0 ? SonaPalette.yellow : Color.white)
                            .shadow(color:.black.opacity(0.16), radius:2, y:1)
                            .position(x:w * [0.92,0.38,0.08,0.81,0.46][n],
                                      y:h * [0.32,0.24,0.68,0.78,0.74][n])
                    }
                }
            }
            .frame(width:w, height:h)
            .clipShape(RoundedRectangle(cornerRadius:min(26, h * 0.16),style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:min(26, h * 0.16),style:.continuous)
                .strokeBorder(.white.opacity(0.65), lineWidth:2))
        }
        .accessibilityElement(children:.ignore)
        .accessibilityLabel("\(activity.buddy.capitalized) with a \(picture) in a \(step.world) scene")
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(response:0.44,dampingFraction:0.72)) { entered = true }
        }
    }
}

/// Tapping a stop previews the scene or shows the child's finished picture.
/// Only NativeSayPlayRound can open a playable turn or grant progress.
@MainActor struct StudioWorldMap: View {
    let activity: StudioActivity
    let paints: StudioPaints
    let done: Bool
    let onStart: @MainActor () -> Void
    let onExit: @MainActor () -> Void
    @State private var chosenStop: Int?
    private var selected: Int { chosenStop ?? (done && !isAlbum ? activity.steps.count - 1 : 0) }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    private var isAlbum: Bool { activity.play == "color" }
    private var hasArt: Bool { !paints.values.allSatisfy(\.isEmpty) }
    private var headline: String {
        if done { return isAlbum ? "My gallery" : "Mission complete!" }
        return activity.title
    }
    private var destination: String {
        switch activity.play {
        case "color": return "Start coloring"
        case "build": return "Start building"
        case "race": return "Start the race"
        default: return "Start my adventure"
        }
    }

    var body: some View {
        GeometryReader { box in
            ScrollView {
                mapContent(height: min(320, max(168, box.size.height * 0.30)))
                    .frame(maxWidth:570, minHeight:box.size.height)
                    .frame(maxWidth:.infinity)
            }
        }.buttonStyle(SonaPressStyle())
    }

    func mapContent(height: CGFloat) -> some View {
        VStack(spacing:16) {
            HStack(spacing:10) {
                Button(action:onExit) {
                    Image(systemName:"chevron.left").font(.headline)
                        .frame(width:44, height:44).background(.white,in:Circle())
                }.accessibilityLabel("Back to Games")
                Spacer(minLength:0)
                Label(activity.journeyTitle, systemImage:done ? "star.fill" : "sparkles")
                    .font(.system(.subheadline,design:.rounded).weight(.heavy))
                    .foregroundStyle(SonaPalette.teal)
                    .padding(.vertical,8).padding(.horizontal,14).background(SonaPalette.mint,in:Capsule())
            }
            Text(headline).font(.system(.largeTitle,design:.rounded).weight(.heavy))
                .multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
                .accessibilityAddTraits(.isHeader)
            Group {
                if !StudioEngine.classic.contains(activity.route[selected]) {
                    StudioIllustration(activity:activity, index:selected, celebrating:done)
                } else {
                    StudioWorldScene(activity:activity,index:selected,paints:paints,celebrating:done)
                }
            }
                .frame(height:height).id(selected)
                .transition(.opacity)
                .shadow(color:SonaPalette.ink.opacity(0.16),radius:8,y:5)
            if isAlbum {
                album
            } else {
                stops
            }
            VStack(spacing:7) {
                Text("\(selected + 1) of \(activity.steps.count)  ·  " +
                    (isAlbum ? activity.picture(at:selected).capitalized : activity.station(selected).name))
                    .font(.system(.subheadline,design:.rounded).weight(.heavy)).foregroundStyle(SonaPalette.teal)
                Text(activity.steps[selected].text)
                    .font(.system(.body,design:.rounded).weight(.semibold))
                    .multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
            }
            .padding(.vertical,15).padding(.horizontal,16).frame(maxWidth:.infinity)
            .background(.white,in:RoundedRectangle(cornerRadius:22,style:.continuous))
            .accessibilityElement(children:.combine)
            if !done {
                Text("Say a word to open each stop.").font(.system(.callout,design:.rounded).weight(.semibold))
                    .foregroundStyle(SonaPalette.muted)
            }
            Button(action:onStart) {
                Label(done ? "Play again" : destination, systemImage:done ? "arrow.clockwise" : "play.fill").studioPrimary()
            }
            .accessibilityIdentifier("studio-begin")
            if done {
                StudioPassportVisitLink()
                Button("Back to Games",action:onExit)
                    .font(.system(.headline, design:.rounded)).frame(minHeight:44)
            }
        }.padding(.horizontal,20).padding(.vertical,14)
    }

    private func select(_ i: Int) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration:0.22)) { chosenStop = i }
    }

    private var album: some View {
        LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:9),
                                count:typeSize.isAccessibilitySize ? 2 : activity.steps.count == 4 ? 4 : 3), spacing:9) {
            ForEach(activity.steps.indices,id:\.self) { i in
                let picture = activity.picture(at:i)
                Button { select(i) } label: {
                    StudioVehicle(picture:picture,paints:paints[picture] ?? [:],
                                  palette:activity.worldDesign.colors,filled:!hasArt && !done,decals:activity.decals)
                        .aspectRatio(4/3 as CGFloat,contentMode:.fit).padding(4)
                        .frame(maxWidth:.infinity,minHeight:50)
                        .background(.white,in:RoundedRectangle(cornerRadius:14))
                        .overlay(RoundedRectangle(cornerRadius:14)
                            .strokeBorder(selected == i ? SonaPalette.teal : .clear, lineWidth:3))
                }
                .accessibilityLabel("Picture \(i + 1), \(picture)")
                .accessibilityAddTraits(selected == i ? .isSelected : [])
            }
        }
    }

    private var stops: some View {
        HStack(spacing:0) {
            ForEach(activity.steps.indices,id:\.self) { i in
                let station = activity.station(i)
                Button { select(i) } label: {
                    ZStack {
                        Circle().fill(selected == i ? SonaPalette.teal : done ? SonaPalette.yellow : .white)
                        if done {
                            Text(activity.steps[i].item).font(.system(size:22))
                        } else {
                            Image(systemName:station.icon).font(.system(size:17,weight:.bold))
                                .foregroundStyle(selected == i ? .white : SonaPalette.ink)
                        }
                    }
                    .frame(width:40, height:40)
                    .overlay(Circle().strokeBorder(.white,lineWidth:2))
                    .shadow(color:SonaPalette.ink.opacity(0.14),radius:0,y:3)
                    .frame(maxWidth:.infinity,minHeight:52)
                    .contentShape(Rectangle())
                }
                .offset(y:i.isMultiple(of:2) ? 7 : -7)
                .accessibilityLabel("Stop \(i + 1), \(station.name)")
                .accessibilityAddTraits(selected == i ? .isSelected : [])
                .accessibilityIdentifier("studio-stop-\(i)")
            }
        }
        .background(GeometryReader { box in
            Path { path in
                let gap = box.size.width / CGFloat(activity.steps.count)
                for i in activity.steps.indices {
                    let x = gap * (CGFloat(i) + 0.5), y = box.size.height / 2
                    let offset:CGFloat = i.isMultiple(of:2) ? 7 : -7
                    if i == 0 { path.move(to:CGPoint(x:x, y:y+offset)) }
                    else { path.addCurve(to:CGPoint(x:x,y:y+offset), control1:CGPoint(x:x-gap/2,y:y-offset),
                                         control2:CGPoint(x:x-gap/2,y:y+offset)) }
                }
            }.stroke(SonaPalette.teal.opacity(0.5),style:StrokeStyle(lineWidth:3,lineCap:.round,dash:[3,6]))
        })
    }
}
#endif
