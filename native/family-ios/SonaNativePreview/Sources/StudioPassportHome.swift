#if DEBUG || SONA_STUDIO
import SwiftUI

/// Set only by the app's protected Studio presentation. The host rechecks
/// identity, assignment, activity edition and current cover before routing.
struct StudioPassportShortcut {
    let library: StudioLibrary
    let seat: StudioPassportSeat
    let visit: @MainActor () -> Void
}

private enum StudioPassportShortcutKey: EnvironmentKey {
    static let defaultValue: StudioPassportShortcut? = nil
}

extension EnvironmentValues {
    var studioIslandShortcut: StudioPassportShortcut? {
        get { self[StudioPassportShortcutKey.self] }
        set { self[StudioPassportShortcutKey.self] = newValue }
    }
}

@MainActor struct StudioPassportVisitLink: View {
    @Environment(\.studioIslandShortcut) private var shortcut

    var body: some View {
        if let shortcut, let page = shortcut.library.page(for:shortcut.seat), page.stars > 0 {
            Button { shortcut.visit() } label: {
                HStack(spacing:9) {
                    Image(systemName:"star.fill")
                        .foregroundStyle(Color(red:0.60,green:0.33,blue:0.02))
                        .accessibilityHidden(true)
                    Text(page.stars == 1 ? "Visit my island · 1 star" : "Visit my island · \(page.stars) stars")
                        .font(.system(.headline,design:.rounded).weight(.heavy))
                        .fixedSize(horizontal:false,vertical:true)
                        .multilineTextAlignment(.center)
                    Image(systemName:"chevron.right").font(.subheadline.bold()).accessibilityHidden(true)
                }
                .foregroundStyle(SonaPalette.ink)
                .padding(.horizontal,14).padding(.vertical,10)
                .frame(minHeight:48)
                .background(SonaPalette.yellow,in:RoundedRectangle(cornerRadius:17))
            }
            .buttonStyle(SonaPressStyle())
            .accessibilityHint("Open your treasures and bonus adventures.")
            .accessibilityIdentifier("studio-visit-island")
        }
    }
}

/// Reachable from the tab bar only while the active assignment permits at
/// least one shelf item. Replays go through the same guarded launch as Games
/// and Books. Each separate copy of a game has an independent island.
@MainActor struct StudioPassportHome: View {
    @ObservedObject var library: StudioLibrary
    let owner: StudioOwner
    let seats: [StudioPassportSeat]
    let simple: Bool
    let open: @MainActor (StudioActivity) -> Void
    @State private var choosing = false

    private var active: StudioPassportSeat? {
        if let recent = seats.first(where:{ $0.id == library.latestIsland }) { return recent }
        for id in library.passport.recent {
            if let seat = seats.first(where:{ !$0.borrowed && $0.activity.id == id }) { return seat }
        }
        return seats.first
    }

    var body: some View {
        Group {
            if library.context?.owner == owner, let seat = active, let page = library.page(for:seat) {
                if choosing && seats.count > 1 {
                    picker(current:seat)
                } else {
                    StudioPassportVisit(
                        seat:seat, page:page, paints:library.paints(for:seat.activity,owner:owner),
                        choices:seats.count, simple:simple || seat.activity.worldDesign.difficulty == "easy",
                        temporary:seat.borrowed || !library.passport.remembers,
                        saveFailed:!seat.borrowed && library.passportSaveFailed,
                        choose:{ choosing = true },
                        play:{
                            guard library.page(for:seat) != nil else { return }
                            open(seat.activity)
                        },
                        decorate:{ _ = library.decorate($0,for:seat) },
                        win:{ _ = library.finishBonus($0,for:seat) }
                    ).id(seat.id)
                }
            }
        }
        .onChange(of:library.latestIsland) { _ in choosing = false }
        .onChange(of:seats) { next in
            if next.count < 2 { choosing = false }
        }
        .frame(maxWidth:.infinity,maxHeight:.infinity)
        .font(.system(.body,design:.rounded))
        .foregroundStyle(SonaPalette.ink)
        .tint(SonaPalette.teal)
        .background(SonaPalette.paper.ignoresSafeArea())
        .privacySensitive()
        .accessibilityIdentifier("studio-my-world")
    }

    private func picker(current: StudioPassportSeat) -> some View {
        ScrollView {
            VStack(alignment:.leading,spacing:12) {
                Button { choosing = false } label: {
                    Label("My world",systemImage:"chevron.left").font(.headline).frame(minHeight:44)
                }
                Text("Pick an island")
                    .font(.system(.largeTitle,design:.rounded).weight(.heavy))
                    .accessibilityAddTraits(.isHeader)
                ForEach(seats) { seat in
                    if let page = library.page(for:seat) {
                        Button {
                            guard library.chooseIsland(seat) else { return }
                            choosing = false
                        } label: {
                            HStack(spacing:12) {
                                ZStack {
                                    Image("customize-" + seat.activity.world).resizable().scaledToFill()
                                        .frame(width:76,height:76).clipped()
                                    StudioPassportBuddy(activity:seat.activity,pose:"rest")
                                        .frame(width:64,height:64)
                                }.clipShape(RoundedRectangle(cornerRadius:19))
                                .accessibilityHidden(true)
                                VStack(alignment:.leading,spacing:5) {
                                    Text(seat.activity.title)
                                        .font(.system(.headline,design:.rounded).weight(.heavy))
                                        .fixedSize(horizontal:false,vertical:true)
                                    Text(seat.borrowed ? "From your therapist" : "From your family")
                                        .font(.footnote).foregroundStyle(SonaPalette.muted)
                                    Label("\(page.stars)",systemImage:"star.fill")
                                        .font(.subheadline.bold()).foregroundStyle(SonaPalette.teal)
                                }
                                Spacer(minLength:1)
                                if seat.id == current.id { Image(systemName:"checkmark.circle.fill").foregroundStyle(SonaPalette.teal) }
                            }
                            .padding(12)
                            .multilineTextAlignment(.leading)
                            .background(.white,in:RoundedRectangle(cornerRadius:20))
                        }
                        .buttonStyle(SonaPressStyle())
                        .accessibilityAddTraits(seat.id == current.id ? [.isSelected] : [])
                    }
                }
            }.padding(16).frame(maxWidth:560).frame(maxWidth:.infinity)
        }
    }
}

@MainActor private struct StudioPassportVisit: View {
    let seat: StudioPassportSeat
    let page: StudioPassportPage
    let paints: StudioPaints
    let choices: Int
    let simple, temporary, saveFailed: Bool
    let choose, play: () -> Void
    let decorate: (StudioDecoration) -> Void
    let win: (Int) -> Void
    @State private var game: Int?
    @State private var editing = false

    var body: some View {
        if let game, page.wins.indices.contains(game), page.stars >= StudioPassportPage.bonusCosts[game] {
            ScrollView {
                StudioPassportBonusView(index:game,activity:seat.activity,paint:paints,
                                        simple:simple,round:page.wins[game],
                                        leave:{ self.game = nil },win:{ win(game) })
                    .padding(16).frame(maxWidth:540).frame(maxWidth:.infinity)
            }
        } else {
            ScrollView {
                StudioPassportOverview(activity:seat.activity,page:page,paints:paints,
                                       borrowed:seat.borrowed,choices:choices,temporary:temporary,
                                       saveFailed:saveFailed,editing:$editing,choose:choose,
                                       play:play,decorate:decorate,startBonus:{ game = $0 })
                    .padding(16).frame(maxWidth:540).frame(maxWidth:.infinity)
            }
        }
    }
}

@MainActor struct StudioPassportOverview: View {
    let activity: StudioActivity
    let page: StudioPassportPage
    let paints: StudioPaints
    let borrowed: Bool
    let choices: Int
    let temporary, saveFailed: Bool
    @Binding var editing: Bool
    let choose, play: () -> Void
    let decorate: (StudioDecoration) -> Void
    let startBonus: (Int) -> Void
    @State private var slot = 0
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var prizes: [StudioIslandPrize] { StudioIslandPrize.order(for:activity) }

    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            header
            VStack(alignment:.leading,spacing:12) {
                StudioPassportIsland(activity:activity,page:page,paints:paints,selected:editing ? slot : nil,editing:editing,
                                     place:{ position in
                    slot = position
                    editing = true
                },feature:{ decorate(.feature((page.featured + 1) % activity.islandPictures.count)) })
                .shadow(color:SonaPalette.ink.opacity(0.12),radius:5,y:4)

                VStack(alignment:.leading,spacing:5) {
                    HStack(alignment:.firstTextBaseline,spacing:10) {
                        Text(activity.title)
                            .font(.system(.title2,design:.rounded).weight(.heavy))
                            .fixedSize(horizontal:false,vertical:true)
                            .accessibilityAddTraits(.isHeader)
                        Spacer(minLength:0)
                        HStack(spacing:5) {
                            Image(systemName:"star.fill").foregroundStyle(Color(red:0.60,green:0.33,blue:0.02))
                            Text(String(page.stars))
                        }
                        .font(.system(.headline,design:.rounded).weight(.heavy))
                        .padding(.horizontal,10).padding(.vertical,5)
                        .background(SonaPalette.yellow,in:Capsule())
                        .accessibilityElement(children:.ignore)
                        .accessibilityLabel("\(page.stars) stars")
                    }
                    Text(nextPrize)
                        .font(.system(.subheadline,design:.rounded).weight(.semibold))
                        .foregroundStyle(SonaPalette.muted)
                        .fixedSize(horizontal:false,vertical:true)
                }
                Button(action:play) {
                    Label(playTitle,systemImage:activity.kind == "book" ? "book.fill" : "play.fill")
                        .font(.system(.headline,design:.rounded).weight(.heavy))
                        .foregroundStyle(.white)
                        .padding(.vertical,10).padding(.horizontal,12)
                        .frame(maxWidth:.infinity,minHeight:50)
                        .background(SonaPalette.teal,in:RoundedRectangle(cornerRadius:17))
                }
                .buttonStyle(SonaPressStyle())
                .accessibilityIdentifier("studio-island-replay")
            }
            if saveFailed || temporary {
                Label(saveFailed ? "Your world couldn’t be saved. Keep playing and try again later." :
                        borrowed ? "Your therapist shared this island. Treasures stay for this visit." :
                        "Treasures stay for this visit.",systemImage:saveFailed ? "exclamationmark.circle" : "clock")
                    .font(.system(.footnote,design:.rounded).weight(.medium))
                    .foregroundStyle(SonaPalette.muted).fixedSize(horizontal:false,vertical:true)
            }
            Group {
                if typeSize.isAccessibilitySize {
                    VStack(spacing:5) { tabs }
                } else {
                    HStack(spacing:5) { tabs }
                }
            }
            .padding(5)
            .background(SonaPalette.mint.opacity(0.68),in:RoundedRectangle(cornerRadius:19))
            if editing { collection } else { adventures }
        }
        .frame(maxWidth:.infinity,alignment:.leading)
    }

    @ViewBuilder private var header: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment:.leading,spacing:2) { heading }
        } else {
            HStack { heading }
        }
    }

    @ViewBuilder private var heading: some View {
        Text("My world")
            .font(.system(.largeTitle,design:.rounded).weight(.heavy))
            .frame(maxWidth:.infinity,alignment:.leading)
            .accessibilityAddTraits(.isHeader)
        if choices > 1 {
            Button(action:choose) {
                Label("Islands (\(choices))",systemImage:"square.grid.2x2.fill")
                    .font(.system(.subheadline,design:.rounded).weight(.bold))
                    .foregroundStyle(SonaPalette.teal).padding(.horizontal,12).frame(minHeight:44)
                    .background(.white,in:Capsule())
            }.buttonStyle(SonaPressStyle()).accessibilityIdentifier("studio-islands")
        }
    }

    private var nextPrize: String {
        guard page.stars > 0 else { return "Practice one word to earn a treasure and open your first adventure." }
        guard let next = StudioPassportPage.thresholds.first(where:{ $0 > page.stars }) else {
            return "You found all six treasures! Pick a spot to decorate."
        }
        let count = next - page.stars
        return count == 1 ? "One more star for the \(prizes[page.treasures].name.lowercased())!" :
            "\(count) more stars for the \(prizes[page.treasures].name.lowercased())!"
    }

    private var playTitle: String {
        if activity.kind == "book" { return page.stars == 0 ? "Read my book" : "Read again" }
        return page.stars == 0 ? "Play my game" : "Play again"
    }

    @ViewBuilder private var tabs: some View {
        sectionButton("Adventures",icon:"map.fill",collection:false)
        sectionButton("Decorate",icon:"sparkles",collection:true)
    }

    private func sectionButton(_ label: String, icon: String, collection: Bool) -> some View {
        Button { editing = collection } label: {
            Label(label,systemImage:icon)
                .font(.system(.subheadline,design:.rounded).weight(.heavy))
                .foregroundStyle(editing == collection ? SonaPalette.ink : SonaPalette.teal)
                .frame(maxWidth:.infinity,minHeight:44)
                .background(editing == collection ? Color.white : Color.clear,in:RoundedRectangle(cornerRadius:15))
        }
        .buttonStyle(SonaPressStyle())
        .accessibilityAddTraits(editing == collection ? [.isSelected] : [])
        .accessibilityIdentifier("studio-island-" + label.lowercased())
    }

    private var adventures: some View {
        VStack(alignment:.leading,spacing:10) {
            ForEach(StudioPassportPage.bonusCosts.indices,id:\.self) { index in
                adventure(index)
            }
        }
    }

    private func adventure(_ index: Int) -> some View {
        let cost = StudioPassportPage.bonusCosts[index]
        let unlocked = page.stars >= cost
        return Button {
            guard unlocked else { return }
            startBonus(index)
        } label: {
            HStack(spacing:13) {
                StudioIslandToken(prize:prizes[index*2])
                    .padding(7).frame(width:58,height:58)
                    .background([SonaPalette.mint,SonaPalette.lavender,SonaPalette.yellow][index],
                                in:RoundedRectangle(cornerRadius:18))
                    .accessibilityHidden(true)
                VStack(alignment:.leading,spacing:3) {
                    Text(StudioPassportBonusView.names[index])
                        .font(.system(.headline,design:.rounded).weight(.heavy))
                        .fixedSize(horizontal:false,vertical:true)
                    Text(unlocked ? bonusStatus(index) : cost == 1 ? "Opens at 1 star" : "Opens at \(cost) stars")
                        .font(.system(.subheadline,design:.rounded).weight(.semibold))
                        .foregroundStyle(SonaPalette.muted).fixedSize(horizontal:false,vertical:true)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength:2)
                Image(systemName:unlocked ? "arrow.right.circle.fill" : "lock.fill")
                    .foregroundStyle(unlocked ? SonaPalette.teal : SonaPalette.muted)
                    .font(.title3)
                    .accessibilityHidden(true)
            }
            .padding(12)
            .background(.white,in:RoundedRectangle(cornerRadius:21))
        }
        .buttonStyle(SonaPressStyle())
        .disabled(!unlocked)
        .accessibilityIdentifier("studio-island-bonus-\(index)")
    }

    private func bonusStatus(_ index: Int) -> String {
        let count = page.wins[index]
        if count == 0 { return "Ready to play" }
        return count == 1 ? "Won once · Play again" : "\(count) wins · Play again"
    }

    private var collection: some View {
        VStack(alignment:.leading,spacing:10) {
            Text(page.stars > 0 ? "Choose a treasure for spot \(slot+1)" : "Your treasure shelf")
                .font(.system(.headline,design:.rounded).weight(.heavy))
                .accessibilityAddTraits(.isHeader)
            if page.stars > 0 {
                HStack(spacing:8) {
                    ForEach(0..<3,id:\.self) { i in
                        Button {
                            slot = i
                        } label: {
                            Text(["Left","Middle","Right"][i])
                                .font(.system(.subheadline,design:.rounded).weight(.bold))
                                .frame(maxWidth:.infinity,minHeight:44)
                                .foregroundStyle(slot == i ? Color.white : SonaPalette.teal)
                                .background(slot == i ? SonaPalette.teal : .white,in:RoundedRectangle(cornerRadius:12))
                        }.buttonStyle(SonaPressStyle()).accessibilityAddTraits(slot == i ? [.isSelected] : [])
                    }
                }
            }
            let columns = typeSize.isAccessibilitySize ? 2 : 3
            let spec = GridItem(.flexible(),spacing:8,alignment:.top)
            LazyVGrid(columns:Array(repeating:spec,count:columns),spacing:8) {
                ForEach(prizes.indices,id:\.self) { index in charm(index) }
            }
            if page.stars > 0 {
                Button {
                    decorate(.place(-1,at:slot))
                } label: {
                    Label("Clear spot \(slot+1)",systemImage:"minus.circle")
                        .frame(minHeight:44).foregroundStyle(SonaPalette.teal)
                }.buttonStyle(SonaPressStyle()).disabled(page.display[slot] < 0)
                Text("Change the sky").font(.headline).accessibilityAddTraits(.isHeader)
                ForEach(StudioPassportPage.skyCosts.indices,id:\.self) { index in skyButton(index) }
                if activity.islandPictures.count > 1 {
                    Text("Tap the picture beside your buddy to display a different one.")
                        .font(.footnote).foregroundStyle(SonaPalette.muted)
                }
            }
        }
    }

    private func charm(_ index: Int) -> some View {
        let unlocked = page.treasures > index
        let active = page.display[slot] == index
        let price = StudioPassportPage.thresholds[index]
        return Button {
            withAnimation(reduced ? nil : .spring(response:0.32,dampingFraction:0.72)) {
                decorate(.place(index,at:slot))
            }
        } label: {
            VStack(spacing:4) {
                StudioIslandToken(prize:prizes[index]).frame(width:54,height:54)
                    .opacity(unlocked ? 1 : 0.4).accessibilityHidden(true)
                if unlocked {
                    Text(prizes[index].name)
                        .fixedSize(horizontal:false,vertical:true)
                        .multilineTextAlignment(.center)
                } else {
                    Label(price == 1 ? "1 star" : "\(price) stars",systemImage:"lock.fill")
                }
            }
            .font(.system(.caption,design:.rounded).weight(.bold))
            .padding(.horizontal,4).padding(.vertical,10)
            .frame(maxWidth:.infinity,minHeight:102)
            .background(active ? SonaPalette.yellow : .white,in:RoundedRectangle(cornerRadius:16))
        }
        .buttonStyle(SonaPressStyle())
        .disabled(!unlocked)
        .accessibilityAddTraits(active ? [.isSelected] : [])
        .accessibilityIdentifier("studio-island-charm-\(index)")
    }

    private func skyButton(_ index: Int) -> some View {
        let allowed = page.stars >= StudioPassportPage.skyCosts[index]
        return Button {
            withAnimation(reduced ? nil : .easeInOut(duration:0.35)) { decorate(.sky(index)) }
        } label: {
            HStack {
                Label(["Day","Sunset","Starlight"][index],systemImage:["sun.max.fill","sunset.fill","moon.stars.fill"][index])
                Spacer()
                if !allowed {
                    Label("\(StudioPassportPage.skyCosts[index]) stars",systemImage:"lock.fill").font(.footnote)
                } else if index == page.sky {
                    Image(systemName:"checkmark.circle.fill")
                }
            }
            .font(.system(.subheadline,design:.rounded).weight(.bold))
            .padding(.horizontal,12).frame(maxWidth:.infinity,minHeight:48)
            .background(index == page.sky ? SonaPalette.mint : .white,in:RoundedRectangle(cornerRadius:15))
        }
        .buttonStyle(SonaPressStyle()).disabled(!allowed)
        .accessibilityAddTraits(page.sky == index ? [.isSelected] : [])
    }
}
#endif
