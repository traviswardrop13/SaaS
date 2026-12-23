import SwiftUI

private typealias LocalValue<T> = SwiftUI.State<T>
@main @MainActor struct SonaReviewApp: App {
    @StateObject private var store = ReviewStore()
    private let pairs: [ReviewPair]
    init() {
        pairs = ReviewPair.load()
        #if os(macOS)
        if CommandLine.arguments.contains("--check-content") {
            guard pairs.count == 50, pairs.flatMap({ [$0.current,$0.earlier] }).allSatisfy({ p in
                guard let a=StudioOriginal.compile(p.brief,p.manuscript) else {return false}
                return StudioOriginal.read(a)
            }) else { print("Failed to load the review content");exit(2) }
            print("Loaded 50 pairs and validated both versions in the app bundle.")
            exit(0)
        }
        #endif
    }
    var body: some Scene {
        WindowGroup {
            ReviewRoot(store:store,pairs:pairs)
                #if os(macOS)
                .frame(minWidth:720,idealWidth:1080,minHeight:540,idealHeight:790)
                #endif
        }
        #if os(macOS)
        .defaultSize(width:1080,height:790)
        #endif
    }
}

@MainActor private struct ReviewRoot: View {
    @ObservedObject var store:ReviewStore
    let pairs:[ReviewPair]
    @StateObject private var sound = StudioQuestSound()
    @LocalValue private var audible=false
    @LocalValue private var queue=[ReviewPair]()
    @LocalValue private var position:Int?
    @LocalValue private var earlier=false
    @Environment(\.scenePhase) private var phase
    private func close() {
        sound.stop()
        position=nil
    }
    var body: some View {
        ZStack {
            if pairs.isEmpty {
                VStack(spacing:14) {
                    Image(systemName:"exclamationmark.triangle").font(.title)
                    Text("The project files couldn’t open.").font(.title2.bold())
                    Text("Reopen the original Sona Review app with its bundled files.").multilineTextAlignment(.center)
                }.padding()
            } else {
                ReviewShelf(pairs:pairs,store:store,open:{ selected,old,visible in
                    earlier=old
                    queue=visible
                    position=visible.firstIndex(where:{ $0.id==selected.id })
                },sound:$audible)
                    .opacity(position==nil ? 1:0).allowsHitTesting(position==nil).disabled(position != nil)
                    .accessibilityHidden(position != nil)
                if let i=position,queue.indices.contains(i) {
                    ReviewPlayer(pair:queue[i],store:store,startEarlier:earlier,onClose:close,onNext:{ old in
                        sound.stop()
                        earlier=old
                        if i+1 < queue.count {position=i+1} else {close()}
                    },audioEnabled:$audible).id(queue[i].id)
                    .environment(\.studioQuestSound,sound)
                    .environment(\.studioQuestVolume,audible ? Float(0.42):nil)
                }
            }
        }
        .onChange(of:phase) { if $0 != .active {sound.stop()} }
        .onChange(of:audible) { if !$0 {sound.stop()} }
        .preferredColorScheme(.light)
    }
}
