#if os(macOS) && !STUDIO_ART_GEOMETRY_ONLY
import SwiftUI

// Standalone, in-memory substitutes for the iOS archive's display values.
// This target has no StudioLibrary, family connection, speech gate or ledger.
typealias StudioPaints = [String:[String:Int]]

extension StudioActivity {
    var islandPictures: [String] {
        let gallery = route.indices.filter { route[$0] == "color" }.map { picture(at:$0) }
        let motifs = steps.compactMap { $0.scene?.motif } + interests.compactMap { StudioDesign.pictures[$0] }
        var seen = Set<String>()
        return Array((gallery + motifs + [worldDesign.vehicle]).filter { seen.insert($0).inserted }.prefix(6))
    }
}

struct StudioPassportPage {
    static let stages = [0,1,2,4,6,9,12]
    static let costs = [1,4,9]
    static let skies = [0,2,6]
    let stars: Int
    var display: [Int]
    var featured = 0
    var sky = 0
    var treasures: Int { Self.stages.dropFirst().prefix { $0 <= stars }.count }

    init(stars: Int) {
        self.stars = stars
        self.display = (0..<3).map { Self.stages[$0+1] <= stars ? $0 : -1 }
    }

    mutating func place(_ prize: Int, at slot: Int) {
        guard display.indices.contains(slot), (-1..<treasures).contains(prize) else { return }
        if prize >= 0, let old = display.firstIndex(of:prize) { display.swapAt(old,slot) }
        else { display[slot] = prize }
    }
}

/// Everything here ends with this sheet. Selecting a stage simulates the look
/// of an island without creating a practice record, a profile or a purchase.
@MainActor struct IslandPreview: View {
    let activity: StudioActivity
    var paints: StudioPaints = [:]
    @Environment(\.dismiss) private var dismiss
    @State private var stage = 12
    @State private var selected = 0
    @State private var islands: [Int:StudioPassportPage] = [:]
    @State private var bonus: Int?
    @State private var rounds = [0,0,0]
    @State private var simple = false

    private var page: StudioPassportPage { islands[stage] ?? StudioPassportPage(stars:stage) }
    private var prizes: [StudioIslandPrize] { StudioIslandPrize.order(for:activity) }
    private var positions: [String] { ["Left","Middle","Right"] }

    var body: some View {
        VStack(spacing:0) {
            HStack(alignment:.center,spacing:14) {
                VStack(alignment:.leading,spacing:3) {
                    Text("My world").font(.system(size:24,weight:.heavy,design:.rounded))
                        .accessibilityAddTraits(.isHeader)
                    Label("Offline preview · No microphone or recorded practice",systemImage:"mic.slash.fill")
                        .font(.system(size:12,weight:.semibold,design:.rounded))
                        .foregroundStyle(SonaPalette.muted)
                }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
                    .controlSize(.large)
                    .accessibilityIdentifier("review-island-close")
            }
            .padding(.horizontal,22).padding(.vertical,13)
            Divider()
            if let bonus, stage >= StudioPassportPage.costs[bonus] {
                ScrollView {
                    StudioPassportBonusView(index:bonus,activity:activity,paint:paints,
                                            simple:simple || activity.worldDesign.difficulty == "easy",
                                            round:rounds[bonus],leave:{ self.bonus = nil },
                                            win:{ rounds[bonus] = (rounds[bonus]+1) % 10_000 })
                        .frame(width:348).padding(.vertical,10)
                        .frame(maxWidth:.infinity)
                }
            } else {
                tour
            }
        }
        .frame(width:640,height:680)
        .background(SonaPalette.paper)
        .font(.system(.body,design:.rounded))
        .foregroundStyle(SonaPalette.ink)
        .tint(SonaPalette.teal)
        .preferredColorScheme(.light)
        .onExitCommand { dismiss() }
        .onChange(of:activity.id) { _, _ in
            islands = [:]; selected = 0; bonus = nil; stage = 12; rounds = [0,0,0]
        }
    }

    private var tour: some View {
        VStack(alignment:.leading,spacing:13) {
            HStack(spacing:14) {
                Label("Simulated stars",systemImage:"star.fill")
                    .font(.system(.headline,design:.rounded).weight(.heavy))
                Picker("Simulated stars",selection:$stage) {
                    ForEach(StudioPassportPage.stages,id:\.self) { number in Text(String(number)).tag(number) }
                }
                .labelsHidden().pickerStyle(.segmented)
                .accessibilityIdentifier("review-island-stars")
            }
            HStack(alignment:.center,spacing:16) {
                StudioPassportIsland(activity:activity,page:page,paints:paints,
                                     selected:stage > 0 ? selected : nil,editing:true,
                                     place:{ selected = $0 },feature:changePicture)
                    .frame(width:375)
                sidePanel
            }
            HStack {
                Text(stage > 0 ? "Decorate the \(positions[selected].lowercased()) spot" : "Choose a star level to decorate")
                    .font(.system(.headline,design:.rounded).weight(.heavy))
                Spacer()
                Button("Clear spot") { edit { $0.place(-1,at:selected) } }
                    .disabled(page.display[selected] < 0)
            }
            HStack(spacing:8) {
                ForEach(prizes.indices,id:\.self) { i in prizeButton(i) }
            }
            HStack {
                Text("Bonus adventures").font(.system(.headline,design:.rounded).weight(.heavy))
                Spacer()
                Toggle("Simple play",isOn:$simple)
                    .toggleStyle(.switch).controlSize(.small)
                    .disabled(activity.worldDesign.difficulty == "easy")
            }
            HStack(spacing:8) {
                ForEach(StudioPassportPage.costs.indices,id:\.self) { i in bonusButton(i) }
            }
        }
        .padding(.horizontal,22).padding(.vertical,15)
        .frame(maxWidth:.infinity,maxHeight:.infinity)
        .onAppear { if activity.worldDesign.difficulty == "easy" { simple = true } }
    }

    private var sidePanel: some View {
        VStack(alignment:.leading,spacing:10) {
            Text(activity.title)
                .font(.system(size:17,weight:.heavy,design:.rounded))
                .lineLimit(3).fixedSize(horizontal:false,vertical:true)
                .help(activity.title)
            Picker("Display spot",selection:$selected) {
                ForEach(0..<3,id:\.self) { index in Text(positions[index]).tag(index) }
            }
            .labelsHidden().pickerStyle(.segmented).disabled(stage == 0)
            .accessibilityIdentifier("review-island-position")
            VStack(alignment:.leading,spacing:6) {
                Text("Change the sky").font(.subheadline.bold()).foregroundStyle(SonaPalette.muted)
                HStack(spacing:7) {
                    ForEach(0..<3,id:\.self) { value in
                        let allowed = stage >= StudioPassportPage.skies[value]
                        let name = ["Day","Sunset","Starlight"][value]
                        Button { edit { $0.sky = value } } label: {
                            Image(systemName:allowed ? ["sun.max.fill","sunset.fill","moon.stars.fill"][value] : "lock.fill")
                                .font(.system(size:17,weight:.bold))
                                .frame(maxWidth:.infinity,minHeight:37)
                                .background(page.sky == value ? SonaPalette.yellow : .white,
                                            in:RoundedRectangle(cornerRadius:12))
                        }
                        .buttonStyle(SonaPressStyle()).disabled(!allowed)
                        .accessibilityLabel(Text(name))
                        .accessibilityAddTraits(page.sky == value ? [.isSelected] : [])
                        .help(allowed ? name : "Opens at \(StudioPassportPage.skies[value]) stars")
                    }
                }
            }
            Button(action:changePicture) {
                Label("Next picture",systemImage:"photo.on.rectangle.angled")
                    .font(.system(.body,design:.rounded).weight(.bold))
                    .frame(maxWidth:.infinity,minHeight:35)
                    .foregroundStyle(.white)
                    .background(SonaPalette.teal,in:RoundedRectangle(cornerRadius:12))
            }
            .buttonStyle(SonaPressStyle())
            .disabled(stage == 0 || activity.islandPictures.count < 2)
            .opacity(stage == 0 || activity.islandPictures.count < 2 ? 0.52 : 1)
            Text("Tap your buddy to say hello.")
                .font(.system(.footnote,design:.rounded).weight(.medium))
                .foregroundStyle(SonaPalette.muted)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }

    private func prizeButton(_ index: Int) -> some View {
        let available = index < page.treasures
        let cost = StudioPassportPage.stages[index+1]
        return Button { edit { $0.place(index,at:selected) } } label: {
            VStack(spacing:3) {
                StudioIslandToken(prize:prizes[index]).frame(width:46,height:46)
                    .opacity(available ? 1 : 0.35).accessibilityHidden(true)
                if available {
                    Text(prizes[index].name)
                } else {
                    Label(cost == 1 ? "1 star" : "\(cost) stars",systemImage:"lock.fill")
                }
            }
            .font(.system(size:11,weight:.bold,design:.rounded))
            .frame(maxWidth:.infinity,minHeight:79)
            .background(page.display[selected] == index ? SonaPalette.yellow : .white,
                        in:RoundedRectangle(cornerRadius:16))
        }
        .buttonStyle(SonaPressStyle()).disabled(!available)
        .accessibilityAddTraits(page.display[selected] == index ? [.isSelected] : [])
        .accessibilityIdentifier("review-island-prize-\(index)")
    }

    private func bonusButton(_ index: Int) -> some View {
        let cost = StudioPassportPage.costs[index]
        let available = stage >= cost
        return Button {
            if available { bonus = index }
        } label: {
            HStack(spacing:8) {
                StudioIslandToken(prize:prizes[index*2])
                    .frame(width:34,height:34).accessibilityHidden(true)
                VStack(alignment:.leading,spacing:3) {
                    Text(StudioPassportBonusView.names[index])
                        .font(.system(.body,design:.rounded).weight(.heavy))
                    Label(available ? "Play" : cost == 1 ? "1 star" : "\(cost) stars",
                          systemImage:available ? "play.fill" : "lock.fill")
                        .font(.system(.footnote,design:.rounded).weight(.bold))
                        .foregroundStyle(available ? SonaPalette.teal : SonaPalette.muted)
                }
            }
            .padding(.horizontal,12)
            .frame(maxWidth:.infinity,minHeight:59,alignment:.leading)
            .background(available ? SonaPalette.mint : .white,in:RoundedRectangle(cornerRadius:16))
        }
        .buttonStyle(SonaPressStyle()).disabled(!available)
        .accessibilityIdentifier("review-island-bonus-\(index)")
    }

    private func changePicture() {
        guard stage > 0 else { return }
        let count = activity.islandPictures.count
        edit { $0.featured = ($0.featured + 1) % count }
    }

    private func edit(_ apply: (inout StudioPassportPage) -> Void) {
        var copy = page
        apply(&copy)
        islands[stage] = copy
    }
}
#endif
