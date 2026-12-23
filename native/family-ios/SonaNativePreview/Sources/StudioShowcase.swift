#if DEBUG && !SONA_STUDIO_SALES
import SwiftUI

/// Examples from fictional requests, available only in the adult review build.
/// Never used as a source for a new creation, a substitute for a failed
/// request, a profile lookup or a way around the normal review and save.
struct StudioShowcaseEntry: Decodable, Identifiable {
    let id, category: String
    let brief: StudioOriginalBrief
    let manuscript: StudioManuscript
    var label: String { category=="book" ? "Book" : category=="coloring" ? "Coloring" : "Game" }

    static func load() -> [Self] {
        let url=Bundle.main.url(forResource:"StudioShowcase",withExtension:"json",subdirectory:"Content")
            ?? Bundle.main.url(forResource:"StudioShowcase",withExtension:"json")
        guard let url,let data=try? Data(contentsOf:url),data.count<=4*1024*1024,
              let list=try? JSONDecoder().decode([Self].self,from:data),list.count<=100,
              Set(list.map(\.id)).count==list.count else {return []}
        return list.filter { ["game","book","coloring"].contains($0.category) &&
            ($0.category=="book" ? "book" : "game") == $0.brief.kind && !$0.manuscript.pages.isEmpty }
    }

    func matches(sound:String,category:String,query:String)->Bool {
        guard (sound.isEmpty || brief.sound==sound) && (category.isEmpty || self.category==category) else {return false}
        let terms=query.split(whereSeparator:{$0.isWhitespace})
        let text=[manuscript.title,brief.idea,brief.sound,label].joined(separator:" ")
        return terms.allSatisfy { text.localizedCaseInsensitiveContains(String($0)) }
    }
}

@MainActor struct StudioShowcase: View {
    let onOpen: (StudioShowcaseEntry) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var projects=[StudioShowcaseEntry]()
    @State private var sound=""
    @State private var search=""
    @State private var category=""
    @State private var selected:String?
    @State private var error:String?
    private let ink=Color(red:0.11,green:0.15,blue:0.26)
    private let teal=Color(red:0.08,green:0.42,blue:0.4)
    private let paper=Color(red:1,green:0.985,blue:0.95)
    private var results:[StudioShowcaseEntry] {
        projects.filter { $0.matches(sound:sound,category:category,query:search) }
    }
    private var sounds:[String] {Set(projects.map { $0.brief.sound }).sorted()}

    var body:some View {
        VStack(spacing:0) {
            heading
            Divider()
            ScrollView {
                if let error { Text(error).padding(20) }
                if results.isEmpty {
                    VStack(spacing:12) {
                        Image(systemName:"magnifyingglass").font(.largeTitle)
                        Text("No projects match").font(.headline)
                        Button("Show all projects") { sound="";category="";search="" }
                            .frame(minHeight:44).foregroundColor(teal)
                    }.padding(28)
                } else {
                    LazyVGrid(columns:[GridItem(.adaptive(minimum:238,maximum:400),spacing:16,alignment:.top)],
                              alignment:.leading,spacing:18) {
                        ForEach(results) { project in card(project) }
                    }.padding(16)
                }
            }
        }.foregroundColor(ink).background(paper.ignoresSafeArea())
        .preferredColorScheme(.light)
        .tint(teal)
        .onAppear {projects=StudioShowcaseEntry.load()}
        #if os(macOS)
        .frame(minWidth:710,idealWidth:920,minHeight:560,idealHeight:690)
        #endif
    }

    private var heading:some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Text("Project shelf").font(.system(.title2,design:.rounded).weight(.heavy))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName:"xmark").font(.headline).frame(width:44,height:44).background(.white,in:Circle())
                }.buttonStyle(.plain).accessibilityLabel("Close shelf")
            }
            HStack {
                Image(systemName:"magnifyingglass")
                TextField("Search interests or titles",text:$search).textFieldStyle(.plain)
                if !search.isEmpty {
                    Button { search="" } label: { Image(systemName:"xmark.circle.fill") }
                        .buttonStyle(.plain).accessibilityLabel("Clear search")
                }
            }.padding(.horizontal,14).frame(minHeight:44).background(.white,in:RoundedRectangle(cornerRadius:14))
            HStack {
                Menu {
                    Button("All types"){category=""}
                    Button("Games"){category="game"}
                    Button("Books"){category="book"}
                    Button("Coloring"){category="coloring"}
                } label: {
                    Text(category.isEmpty ? "All types" : category=="book" ? "Books" : category=="game" ? "Games" : "Coloring")
                }.accessibilityLabel("Activity type")
                Menu {
                    Button("All sounds"){sound=""}
                    ForEach(sounds,id:\.self) { s in Button(s) { sound=s } }
                } label: { Text(sound.isEmpty ? "All sounds" : sound+" sound") }
                    .accessibilityLabel("Practice sound")
                Spacer(minLength:4)
                Text("\(results.count) of \(projects.count)").font(.caption.bold())
            }.font(.callout.bold()).foregroundColor(teal).frame(minHeight:36)
        }.padding(.horizontal,18).padding(.top,10).padding(.bottom,6)
    }

    private func card(_ entry:StudioShowcaseEntry)->some View {
        VStack(alignment:.leading,spacing:0) {
            Button {
                guard let item=StudioOriginal.compile(entry.brief,entry.manuscript),item.isValid else {
                    error="This project couldn’t open. Your current work is unchanged."
                    return
                }
                dismiss()
                onOpen(entry)
            } label: {
                VStack(alignment:.leading,spacing:9) {
                    if let text=entry.manuscript.pages.first?.script {
                        StudioScriptPoster(source:text,book:entry.category=="book")
                            .aspectRatio(4.0/3.0,contentMode:.fit).allowsHitTesting(false)
                    }
                    HStack {
                        Text("\(entry.label) · \(entry.brief.sound) sound")
                        Spacer()
                        Image(systemName:"arrow.up.right")
                    }.font(.subheadline.bold()).foregroundColor(teal).padding(.horizontal,14)
                    Text(verbatim:entry.manuscript.title)
                        .font(.system(.title3,design:.rounded).weight(.heavy))
                        .fixedSize(horizontal:false,vertical:true).padding(.horizontal,14)
                }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityIdentifier("showcase-"+entry.id)
            VStack(alignment:.leading,spacing:6) {
                Button {
                    selected=selected==entry.id ? nil : entry.id
                } label: {
                    HStack(spacing:5) {
                        Text("Read the request")
                        Image(systemName:selected==entry.id ? "chevron.up":"chevron.down")
                    }.font(.callout.bold()).foregroundColor(teal).frame(minHeight:44)
                }.buttonStyle(.plain)
                if selected==entry.id {
                    Text(verbatim:entry.brief.idea).font(.callout)
                        .fixedSize(horizontal:false,vertical:true).padding(.bottom,14)
                }
            }.padding(.horizontal,14)
        }.multilineTextAlignment(.leading).background(.white)
        .clipShape(RoundedRectangle(cornerRadius:20,style:.continuous))
        .overlay(RoundedRectangle(cornerRadius:20,style:.continuous).stroke(ink.opacity(0.10)))
    }
}
#endif
