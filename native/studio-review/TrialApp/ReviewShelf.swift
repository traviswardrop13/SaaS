import SwiftUI
import UniformTypeIdentifiers

private typealias ShelfState<T> = SwiftUI.State<T>

enum ReviewMode: String, CaseIterable {
    case all="All projects", open="To review", flagged="Flagged", reviewed="Reviewed", fixed="8 technical fixes"
    var icon: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .open: return "circle.dotted"
        case .flagged: return "flag.fill"
        case .reviewed: return "checkmark.circle.fill"
        case .fixed: return "wrench.and.screwdriver"
        }
    }
}
struct ReviewQuery {
    var mode = ReviewMode.all
    var category=""
    var sound=""
    var query=""
    var earlier=false

    @MainActor func visible(_ pairs:[ReviewPair], store:ReviewStore) -> [ReviewPair] {
        let matching=pairs.filter { pair in
            guard (category.isEmpty || pair.category == category),
                  (sound.isEmpty || pair.sound == sound), pair.matches(query) else {return false}
            let verdict=store.verdict(pair.id,earlier:earlier)
            switch mode {
            case .all:return true
            case .flagged:return verdict == .revisit
            case .open:return verdict == .open
            case .reviewed:return verdict == .reviewed
            case .fixed:return pair.first != "clear"
            }
        }
        // First row highlights an example of each medium. Keep all other IDs in order.
        let focus = ["16", "38", "48", "25"]
        return focus.compactMap{ id in matching.first{$0.id==id} } + matching.filter{!focus.contains($0.id)}
    }
}
private enum Tint {
    static let paper=Color(red:0.99,green:0.975,blue:0.94)
    static let navy=Color(red:0.105,green:0.17,blue:0.26)
    static let pine=Color(red:0.035,green:0.37,blue:0.34)
    static let mint=Color(red:0.825,green:0.933,blue:0.875)
    static let muted=Color(red:0.28,green:0.35,blue:0.42)
    static let rust=Color(red:0.64,green:0.21,blue:0.11)
    static let line=Color(red:0.90,green:0.89,blue:0.85)
}
private struct ReviewExport: FileDocument {
    static var readableContentTypes:[UTType] { [.html,.json] }
    let data: Data
    init(_ storeData:Data) { data=storeData }
    init(configuration: ReadConfiguration) throws { throw CocoaError(.fileReadUnsupportedScheme) }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        guard !data.isEmpty else {throw CocoaError(.fileWriteUnknown)}
        return FileWrapper(regularFileWithContents:data)
    }
}

@MainActor struct ReviewShelf: View {
    let pairs:[ReviewPair]
    @ObservedObject var store:ReviewStore
    let open:(ReviewPair,Bool,[ReviewPair])->Void
    @Binding var sound:Bool
    @ShelfState private var filter=ReviewQuery()
    @ShelfState private var export:ReviewExport?
    @ShelfState private var saving=false
    @ShelfState private var exportFormat=UTType.html
    @ShelfState private var saveError=false
    @ShelfState private var explaining=false
    @Environment(\.dynamicTypeSize) private var size

    var body:some View {
        GeometryReader { proxy in
            let compact=proxy.size.width<720 || size.isAccessibilitySize
            let visible=filter.visible(pairs,store:store)
            VStack(spacing:0) {
                top(compact:compact)
                ScrollView {
                    VStack(alignment:.leading,spacing:compact ? 14:19) {
                        overview(compact:compact)
                        controls(compact:compact, total:visible.count)
                        if visible.isEmpty {
                            VStack(spacing:12) {
                                Image(systemName:filter.mode.icon).font(.title)
                                Text(filter.mode == .flagged ? "No matching flags" : "No matching projects").font(.headline)
                                Button("Show all projects") { filter=ReviewQuery() }
                                    .padding(14).background(.white,in:Capsule()).foregroundColor(Tint.pine)
                            }.frame(maxWidth:.infinity).padding(.vertical,32)
                        } else {
                            LazyVGrid(columns:[GridItem(.adaptive(minimum:compact ? min(290,max(215,proxy.size.width-32)):234,maximum:compact ? 560:340),spacing:16,alignment:.top)],alignment:.center,spacing:compact ? 11:18) {
                                ForEach(visible) { pair in
                                    Button { open(pair,filter.earlier,visible) } label: {
                                        ReviewCard(pair:pair,earlier:filter.earlier,store:store,compact:compact && !size.isAccessibilitySize)
                                    }
                                    .buttonStyle(.plain).accessibilityIdentifier("project-"+pair.id)
                                }
                            }
                        }
                        Text("For adult review only. No microphone or practice credit.")
                            .font(.footnote).foregroundColor(Tint.muted).padding(.vertical,8)
                    }
                    .padding(.horizontal,compact ? 16:26).padding(.vertical,compact ? 16:22)
                    .frame(maxWidth:1230).frame(maxWidth:.infinity)
                }
            }
        }
        .background(Tint.paper.ignoresSafeArea())
        .font(.system(.body,design:.rounded)).foregroundColor(Tint.navy)
        .tint(Tint.pine).buttonStyle(.plain).preferredColorScheme(.light)
        .fileExporter(isPresented:$saving,document:export,contentType:exportFormat,defaultFilename:"Sona-review") { result in
            if case .failure(let error)=result, (error as NSError).code != NSUserCancelledError {saveError=true}
        }
        .alert("Couldn’t save the file",isPresented:$saveError) {Button("OK"){}}
            message: {Text("Your review is still on this device. Try a different folder.")}
        .alert("Reviewing the projects",isPresented:$explaining) {Button("Got it"){}}
            message: {Text("New and Earlier are two takes on each idea. Open a project and try every round or both endings. Flag anything that needs work. Review marks stay on this device. They do not approve a release. Export a printable summary or a data file with progress and flags for both versions.")}
    }
    private func top(compact:Bool)->some View {
        HStack(spacing:compact ? 6:14) {
            Image(systemName:"square.stack.3d.up.fill").font(.system(size:18,weight:.bold))
                .foregroundColor(.white).frame(width:36,height:36)
                .background(Tint.pine,in:RoundedRectangle(cornerRadius:12))
                .accessibilityHidden(true)
            Text("Sona Review").font(.system(compact ? .headline:.title3,design:.rounded).weight(.heavy))
                .fixedSize(horizontal:false,vertical:true).accessibilityAddTraits(.isHeader)
            Spacer(minLength:0)
            Button {explaining=true} label: { Image(systemName:"questionmark.circle").frame(width:40,height:44) }.accessibilityLabel("How to review")
            Button {sound.toggle()} label: { Image(systemName:sound ? "speaker.wave.2.fill":"speaker.slash.fill").frame(width:40,height:44) }
                .accessibilityLabel(sound ? "Mute game sounds" : "Enable game sounds")
            Menu {
                Button("Printable summary (.html)") {
                    exportFormat = .html
                    export=ReviewExport(Data(ReviewReport.html(pairs:pairs,store:store).utf8))
                    saving=true
                }
                Button("Project data (.json)") {
                    exportFormat = .json
                    export=ReviewExport(store.export())
                    saving=true
                }
            } label: {
                HStack(spacing:8) {
                    Image(systemName:"square.and.arrow.up").offset(y:-2)
                    if !compact {Text("Export review").font(.headline)}
                }.foregroundColor(.white).padding(.horizontal,compact ? 0:16).frame(minWidth:44,minHeight:44)
                    .background(Tint.navy,in:RoundedRectangle(cornerRadius:14))
            }
            .menuIndicator(.hidden)
            #if os(macOS)
            .menuStyle(.borderlessButton)
            #endif
            .fixedSize()
            .accessibilityLabel("Export review for both versions")
        }.font(.body.bold()).padding(.horizontal,compact ? 14:26).padding(.vertical,9)
        .background(.white).overlay(alignment:.bottom){Divider()}
    }
    private func overview(compact:Bool)->some View {
        let reviewed=store.count(.reviewed,earlier:filter.earlier)
        let flags=store.count(.revisit,earlier:filter.earlier)
        return VStack(alignment:.leading,spacing:11) {
            let titleRow=compact ? AnyLayout(VStackLayout(alignment:.leading,spacing:10)):AnyLayout(HStackLayout(spacing:15))
            titleRow {
                VStack(alignment:.leading,spacing:5) {
                    Text("Project shelf").font(.system(compact ? .title2:.largeTitle,design:.rounded).weight(.heavy))
                    Text("Try two versions of each idea. Flag a page or round as you go.")
                        .font(.system(.callout,design:.rounded)).foregroundColor(Tint.muted).fixedSize(horizontal:false,vertical:true)
                }.frame(maxWidth:.infinity,alignment:.leading)
                HStack(spacing:3) {
                    ForEach([false,true],id:\.self) { old in
                        Button {filter.earlier=old;if old && filter.mode == .fixed {filter.mode = .all} } label: {
                            Text(old ? "Earlier":"New").font(.subheadline.bold())
                                .frame(maxWidth:.infinity,minHeight:40)
                                .foregroundColor(filter.earlier==old ? .white:Tint.muted)
                                .background(filter.earlier==old ? Tint.pine:Color.clear,in:RoundedRectangle(cornerRadius:12))
                        }.accessibilityAddTraits(filter.earlier==old ? .isSelected:[])
                    }
                }.padding(4).frame(maxWidth:compact ? .infinity:238).background(.white,in:RoundedRectangle(cornerRadius:16))
            }
            VStack(alignment:.leading,spacing:9) {
                HStack {
                    Text("\(reviewed) of \(pairs.count) reviewed").font(.subheadline.bold())
                    Spacer(minLength:3)
                    Button { filter.mode = filter.mode == .flagged ? .all:.flagged } label: {
                        Label("\(flags) flagged",systemImage:"flag.fill").font(.subheadline.bold()).foregroundColor(flags>0 ? Tint.rust:Tint.muted)
                            .padding(.vertical,10).contentShape(Rectangle())
                    }
                }
                GeometryReader { p in
                    Capsule().fill(Tint.navy.opacity(0.09)).overlay(alignment:.leading) {
                        Capsule().fill(Tint.pine).frame(width:p.size.width*CGFloat(reviewed)/CGFloat(max(1,pairs.count)))
                    }
                }.frame(height:7).accessibilityHidden(true)
            }.padding(.horizontal,16).padding(.bottom,14).padding(.top,4)
                .background(Tint.mint,in:RoundedRectangle(cornerRadius:17))
        }
    }
    private func controls(compact:Bool,total:Int)->some View {
        let layout=compact ? AnyLayout(VStackLayout(alignment:.leading,spacing:8)):AnyLayout(HStackLayout(spacing:10))
        return layout {
            HStack(spacing:10) {
                Image(systemName:"magnifyingglass").foregroundColor(Tint.muted)
                TextField("Find a title, word or number",text:$filter.query).textFieldStyle(.plain)
                if !filter.query.isEmpty {
                    Button {filter.query=""} label:{ Image(systemName:"xmark.circle.fill").frame(width:32,height:44) }.accessibilityLabel("Clear search")
                }
            }.padding(.horizontal,14).frame(minHeight:46)
                .background(.white,in:RoundedRectangle(cornerRadius:14))
                .overlay(RoundedRectangle(cornerRadius:14).stroke(Tint.line))
            ScrollView(.horizontal,showsIndicators:false) {
                HStack(spacing:8) {
                    Menu {
                        ForEach(ReviewMode.allCases,id:\.rawValue) { mode in
                            Button { filter.mode=mode; if mode == .fixed {filter.earlier=false} } label:{
                                Label(mode.rawValue,systemImage:mode==filter.mode ? "checkmark":mode.icon)
                            }
                        }
                    } label: {chip(filter.mode == .all ? "All (\(total))" : filter.mode.rawValue,filter.mode != .all)}
                    Menu {
                        ForEach(["","game","book","coloring"],id:\.self) { category in
                            Button(categoryName(category)) { filter.category=category }
                        }
                    } label: {chip(categoryName(filter.category),!filter.category.isEmpty)}
                    Menu {
                        Button("All sounds"){filter.sound=""}
                        ForEach(Set(pairs.map(\.sound)).sorted(),id:\.self) {sound in Button("/"+sound.lowercased()+"/"){filter.sound=sound}}
                    } label:{chip(filter.sound.isEmpty ? "Sound":"/"+filter.sound.lowercased()+"/",!filter.sound.isEmpty)}
                }
                #if os(macOS)
                .menuStyle(.borderlessButton).menuIndicator(.hidden)
                #endif
            }.fixedSize(horizontal:!compact,vertical:true)
        }
    }
    private func categoryName(_ category:String)->String {
        switch category {case "game":return "Games";case "book":return "Books";case "coloring":return "Coloring";default:return "Type"}
    }
    private func chip(_ title:String,_ active:Bool)->some View {
        HStack(spacing:6) {
            Text(title).font(.system(.subheadline,design:.rounded).weight(.bold))
            Image(systemName:"chevron.down").font(.caption.bold())
        }.fixedSize(horizontal:true,vertical:false).padding(.horizontal,13).frame(minHeight:44)
            .background(active ? Tint.navy:Color.white,in:RoundedRectangle(cornerRadius:13))
            .foregroundColor(active ? Color.white:Tint.navy)
    }
}

@MainActor private struct ReviewCard: View {
    let pair: ReviewPair
    let earlier: Bool
    @ObservedObject var store: ReviewStore
    let compact:Bool
    var body:some View {
        let item=earlier ? pair.earlier:pair.current
        let status=store.verdict(pair.id,earlier:earlier)
        let n=store.seen(pair.id,earlier:earlier).count
        let layout=compact ? AnyLayout(HStackLayout(spacing:13)):AnyLayout(VStackLayout(alignment:.leading,spacing:12))
        return layout {
            StudioScriptPoster(source:item.manuscript.pages[0].script,book:pair.book)
                .frame(width:compact ? 110:nil)
                .allowsHitTesting(false)
            VStack(alignment:.leading,spacing:7) {
                HStack(spacing:5) {
                    Image(systemName:pair.symbol).foregroundColor(Tint.pine)
                    Text(item.label).font(.caption.bold())
                    Spacer(minLength:1)
                    Text("#"+pair.id).font(.caption.monospacedDigit().weight(.semibold)).foregroundColor(Tint.muted)
                }.foregroundColor(Tint.pine)
                Text(item.manuscript.title)
                    .font(.system(compact ? .subheadline:.headline,design:.rounded).weight(.heavy))
                    .lineLimit(3).fixedSize(horizontal:false,vertical:true)
                    .frame(maxWidth:.infinity,alignment:.leading).multilineTextAlignment(.leading)
                HStack(spacing:6) {
                    Text("/"+pair.sound.lowercased()+"/").font(.caption.bold()).foregroundColor(Tint.pine)
                    if status == .reviewed {
                        Label("Reviewed",systemImage:"checkmark.circle.fill").foregroundColor(Tint.pine)
                    } else if status == .revisit {
                        Label("Flagged",systemImage:"flag.fill").foregroundColor(Tint.rust)
                    } else {
                        Text(n>0 ? "\(n) of \(pair.count) \(pair.unit)" : "\(pair.count) \(pair.unit)").foregroundColor(Tint.muted)
                    }
                }.font(.caption.weight(.semibold))
            }.padding(.horizontal,compact ? 0:4).padding(.vertical,compact ? 2:4)
        }.padding(11).frame(maxWidth:.infinity,alignment:.leading)
            .background(.white,in:RoundedRectangle(cornerRadius:22,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:22,style:.continuous).stroke(Tint.line,lineWidth:1))
            .contentShape(Rectangle()).accessibilityElement(children:.combine)
    }
}

/// Keep the human-readable export local. Only bundled titles and page numbers,
/// fixed labels and adult review decisions belong here.
@MainActor enum ReviewReport {
    static func html(pairs:[ReviewPair],store:ReviewStore) -> String {
        func plain(_ text:String) -> String {
            text.replacingOccurrences(of:"&",with:"&amp;").replacingOccurrences(of:"<",with:"&lt;")
                .replacingOccurrences(of:">",with:"&gt;").replacingOccurrences(of:"\"",with:"&quot;")
        }
        var sections=[String]()
        for earlier in [false,true] {
            var rows=[String]()
            let done=store.count(.reviewed,earlier:earlier)
            let flags=store.count(.revisit,earlier:earlier)
            for item in pairs {
                let entry=earlier ? item.earlier:item.current
                let status=store.verdict(item.id,earlier:earlier)
                let pages=store.flaggedPages(item.id,earlier:earlier).filter{$0<item.count}
                let visited=store.seen(item.id,earlier:earlier).count
                guard status != .open || !pages.isEmpty || visited>0 else {continue}
                let label=status == .revisit ? "Flagged":(status == .reviewed ? "Reviewed":"In progress")
                let issues=pages.map { page in
                    let loc = ReviewPlayerRoute(index:page,length:item.current.brief.length,book:item.book)
                    let head = item.category == "coloring" ? "Picture \(page+1)":loc.title
                    let flags = store.flags(item.id,earlier:earlier,page:page).map(\.title).sorted().joined(separator:", ")
                    return "<li><b>\(plain(head))</b> · \(plain(flags))</li>"
                }.joined()
                rows.append("""
                <article><header><h3>\(item.id) · \(plain(entry.manuscript.title))</h3><b class="\(status.rawValue)">\(label)</b></header>
                <p>\(visited) of \(item.count) \(item.unit) · /\(plain(item.sound.lowercased()))/</p>\(issues.isEmpty ? "" : "<ul>"+issues+"</ul>")</article>
                """)
            }
            let info=rows.isEmpty ? "<p>No reviews started.</p>" : rows.joined(separator:"\n")
            sections.append("<section><h2>\(earlier ? "Earlier versions":"New versions")</h2><p>\(done) of \(pairs.count) reviewed · \(flags) flagged</p>\(info)</section>")
        }
        return """
        <!doctype html><html lang="en"><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">
        <title>Sona project review</title>
        <style>
        *{box-sizing:border-box}body{font:16px/1.48 system-ui,sans-serif;margin:36px auto;max-width:820px;padding:0 18px;color:#192a43;background:#fdfaf2}
        h1,h2,h3,p{margin:0}h2{font-size:22px;color:#0d5c51}h3{font-size:17px}
        section{margin:28px 0}article{padding:16px 20px;margin-top:12px;background:white;border:1px solid #d8e4df;border-radius:14px;break-inside:avoid}
        p{color:#536376}header{display:flex;justify-content:space-between;flex-wrap:wrap;gap:8px}.reviewed{color:#096052}.revisit{color:#993615}
        ul{margin:12px 0 0;padding-left:21px}li{padding:3px 0}footer{border-top:1px solid #d8e4df;padding-top:15px;font-size:14px}
        @media print{body{margin:0;padding:0;background:white;font-size:11pt}section h2{break-after:avoid}article{padding:9px 12px}}
        </style><main><h1>Sona project review</h1><p>Only projects with activity are listed. Page numbers match the path in the player.</p>
        \(sections.joined(separator:"\n"))
        <footer>Private working copy. A review mark tracks progress and does not authorize release.</footer></main></html>
        """
    }
}
