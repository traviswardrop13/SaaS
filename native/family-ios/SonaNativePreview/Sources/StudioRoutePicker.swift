#if DEBUG || SONA_STUDIO
import SwiftUI

/// The grown-up can pin a sequence or leave slots for the director.
struct StudioRoutePicker: View {
    let plan: StudioBrief
    @Binding var maker: StudioMaker
    private var route: [String] { plan.engines ?? [] }
    private var groups: [(String,[String])] {
        [("Make & grow",StudioEngine.garden),("Sports",StudioEngine.sports),
         ("Explore",StudioEngine.quest),("Classics",StudioEngine.classic)]
    }

    var body: some View {
        VStack(alignment:.leading,spacing:6) {
            HStack {
                Text("Your game order").font(.system(.headline,design:.rounded))
                Spacer()
                if !route.isEmpty {
                    Button("Auto") { maker.engines = [] }
                        .font(.subheadline.bold()).frame(minHeight:44)
                        .accessibilityLabel("Let Sona choose all games")
                }
            }
            Text("Choose any of 22 games. Sona fills the open spots.")
                .font(.subheadline).fixedSize(horizontal:false,vertical:true)
            ForEach(route.indices,id:\.self) { index in
                HStack(spacing:2) {
                    gameMenu(index)
                    Spacer(minLength:0)
                    if index > 0 {
                        Button {
                            var items = route
                            items.swapAt(index,index-1)
                            maker.engines = items
                        } label: {
                            Image(systemName:"arrow.up").frame(width:44,height:44)
                        }.accessibilityLabel("Move game up")
                    }
                    Button {
                        var items = route
                        items.remove(at:index)
                        maker.engines = items
                    } label: {
                        Image(systemName:"minus.circle").frame(width:44,height:44)
                    }.accessibilityLabel("Remove this game")
                }.background(Color.white,in:RoundedRectangle(cornerRadius:14))
            }
            if route.count < plan.length { gameMenu(route.count) }
            Divider().padding(.vertical,6)
            Text("Game settings").font(.headline)
            options
            Text(plan.design?.difficulty == "easy" ?
                 "Easy play keeps goals small and removes extra obstacles." :
                 "Games use these choices where they fit. Classic puzzles follow their own rules.")
                .font(.footnote).fixedSize(horizontal:false,vertical:true)
        }
        .buttonStyle(.plain)
        .padding(12).background(StudioEditorInk.mint,in:RoundedRectangle(cornerRadius:20))
    }

    private var options:some View {
        let current = maker.rules ?? plan.rules ?? StudioRules()
        return VStack(spacing:2) {
            choice("Goal",current.goal.map(String.init),["2","3","4","5"]) { text in
                var next = current
                next.goal = text.flatMap(Int.init)
                maker.rules = next
            }
            choice("Reward",current.reward,StudioRules.rewards) { text in
                var next = current
                next.reward = text
                maker.rules = next
            }
            choice("Obstacle",current.obstacle,StudioRules.obstacles) { text in
                var next = current
                next.obstacle = text
                maker.rules = next
            }.disabled(plan.design?.difficulty == "easy")
        }
    }

    private func choice(_ title:String,_ chosen:String?,_ options:[String],select:@escaping (String?)->Void) -> some View {
        Menu {
            Button("Automatic") { select(nil) }
            ForEach(options,id:\.self) { name in
                Button(name.capitalized) { select(name) }
            }
        } label: {
            HStack {
                Text(title)
                Spacer()
                Text(chosen?.capitalized ?? "Automatic").fontWeight(.bold)
                Image(systemName:"chevron.down").font(.caption)
            }.frame(minHeight:44)
        }.accessibilityIdentifier("studio-rules-"+title.lowercased())
    }

    private func gameMenu(_ index:Int) -> some View {
        Menu {
            ForEach(groups.indices,id:\.self) { g in
                Menu(groups[g].0) {
                    ForEach(groups[g].1,id:\.self) { key in
                        Button {
                            var items = route
                            guard index <= items.count, index < plan.length else { return }
                            if index == items.count { items.append(key) } else { items[index] = key }
                            maker.engines = items
                        } label: {
                            Label(StudioEngine.names[key] ?? key,systemImage:StudioEngine.icons[key] ?? "star")
                        }
                    }
                }
            }
        } label: {
            Group {
                if route.indices.contains(index) {
                    let engine = route[index]
                    Label("\(index+1). " + (StudioEngine.names[engine] ?? engine),systemImage:StudioEngine.icons[engine] ?? "star")
                } else {
                    Label("Pick game \(index+1) of \(plan.length)", systemImage:"plus.circle.fill")
                }
            }.font(.system(.subheadline,design:.rounded).bold())
                .multilineTextAlignment(.leading).padding(.horizontal,10).frame(minHeight:44)
        }.accessibilityIdentifier("studio-route-\(index)")
    }
}
#endif
