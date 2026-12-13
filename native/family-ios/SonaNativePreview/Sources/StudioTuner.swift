#if DEBUG || SONA_STUDIO
import SwiftUI

@MainActor struct StudioTuner: View {
    @State private var mix:StudioTuning
    let accept: (StudioActivity)->Void
    let cancel: ()->Void
    private let teal=Color(red:0.03,green:0.39,blue:0.41)
    private let ink=Color(red:0.09,green:0.18,blue:0.28)
    private var book:Bool { mix.current.kind == "book" }
    private var index:Int { mix.index }

    init(activity:StudioActivity,index:Int=0,accept:@escaping(StudioActivity)->Void,cancel:@escaping()->Void) {
        var value=StudioTuning(activity)
        value.visit(index)
        _mix=State(initialValue:value)
        self.accept=accept
        self.cancel=cancel
    }

    var body:some View {
        VStack(spacing:0) {
            HStack {
                Button("Cancel",action:cancel).frame(minHeight:44)
                Spacer()
                Text(book ? "Edit pages" : "Edit stops").font(.system(.headline,design:.rounded))
                Spacer()
                Button { mix.undo() } label: {
                    Image(systemName:"arrow.uturn.backward").frame(width:44,height:44)
                }.accessibilityLabel("Undo last change").disabled(!mix.canUndo)
            }.padding(.horizontal,16)
            Divider()
            ScrollView {
                VStack(alignment:.leading,spacing:14) {
                    navigation
                    if let fork=mix.current.fork, index>1 {
                        Picker("Story path",selection:Binding(get:{mix.alternate},set:{mix.visit(index,alternate:$0)})) {
                            Text(fork.left).tag(false)
                            Text(fork.right).tag(true)
                        }.pickerStyle(.menu)
                    }
                    StudioIllustration(activity:mix.reading,index:index)
                        .aspectRatio(5.0/3,contentMode:.fit)
                        .clipShape(RoundedRectangle(cornerRadius:22))
                    Text(mix.reading.steps[index].text).font(.system(.body,design:.rounded).weight(.medium))
                        .fixedSize(horizontal:false,vertical:true)
                    Button {
                        mix.apply(.shuffle)
                    } label: {
                        Label(book ? "New composition" : "Shuffle this stop",systemImage:"shuffle")
                            .font(.headline).frame(maxWidth:.infinity,minHeight:46)
                            .background(teal.opacity(0.10),in:RoundedRectangle(cornerRadius:15))
                    }.buttonStyle(.plain).foregroundStyle(teal)
                    if let level=mix.level { levelChoices(level) }
                    if let scene=mix.scene {
                        Text("Illustration").font(.system(.title3,design:.rounded).bold())
                        VStack(spacing:0) {
                            row("Pose",chosen:scene.pose,labels:StudioDirection.poses) {mix.apply(.pose($0))}
                            Divider()
                            row("Sky",chosen:scene.weather,labels:StudioDirection.weather) {mix.apply(.weather($0))}
                            Divider()
                            row("Picture",chosen:scene.motif,labels:StudioScene.motifs) {mix.apply(.motif($0))}
                            Divider()
                            row("Composition",chosen:String(scene.layout+1),labels:["1","2","3","4"]) { mix.apply(.layout((Int($0) ?? 1)-1)) }
                        }.padding(.horizontal,12).background(.white,in:RoundedRectangle(cornerRadius:18))
                        Text(book ? "The story may set its own weather or pose to match the sentence. The words stay the same." :
                            "These choices change the illustration. Try the game to see how the board plays.")
                            .font(.footnote).fixedSize(horizontal:false,vertical:true)
                    }
                    Button("Reset all changes") { mix.reset() }.frame(minHeight:44).disabled(!mix.changed)
                }.frame(maxWidth:480).padding(18).frame(maxWidth:.infinity)
            }
            Divider()
            Button {
                let copy=mix.copy()
                if mix.changed && copy.isValid { accept(copy) }
            } label: {
                Text("Use edited copy").font(.system(.headline,design:.rounded))
                    .frame(maxWidth:.infinity,minHeight:50)
                    .foregroundStyle(Color.white).background(teal,in:RoundedRectangle(cornerRadius:16))
            }.buttonStyle(.plain).disabled(!mix.changed).opacity(mix.changed ? 1 : 0.5)
                .padding(12).accessibilityIdentifier("studio-tuning-apply")
        }
        .buttonStyle(.plain).tint(teal).foregroundStyle(ink).background(Color(red:1,green:0.97,blue:0.92))
        .preferredColorScheme(.light)
    }

    private var navigation: some View {
        HStack {
            Button { mix.visit(index-1,alternate:mix.alternate) } label: {
                Image(systemName:"chevron.left").frame(width:44,height:44)
            }.disabled(index==0).accessibilityLabel(book ? "Previous page" : "Previous stop")
            Spacer()
            VStack {
                Text("\(book ? "Page" : "Stop") \(index+1) of \(mix.current.steps.count)").font(.subheadline)
                if !book {
                    Text(StudioEngine.names[mix.current.route[index]] ?? "Game")
                        .font(.system(.headline,design:.rounded)).multilineTextAlignment(.center)
                }
            }
            Spacer()
            Button { mix.visit(index+1,alternate:mix.alternate) } label: {
                Image(systemName:"chevron.right").frame(width:44,height:44)
            }.disabled(index+1==mix.current.steps.count).accessibilityLabel(book ? "Next page" : "Next stop")
        }
    }
    @ViewBuilder private func levelChoices(_ level: StudioLevel) -> some View {
        Text("Challenge").font(.system(.title3,design:.rounded).bold())
        VStack(spacing:0) {
            if !StudioEngine.classic.contains(level.engine) {
                row("Goal",chosen:String(level.goal),labels:mix.easy ? ["2","3"] : ["2","3","4","5"]) {mix.apply(.goal(Int($0) ?? 2))}
                Divider()
                row("Variation",chosen:String(level.variant+1),labels:["1","2","3"]) {mix.apply(.variant((Int($0) ?? 1)-1))}
                if !mix.challenges.isEmpty {
                    Divider()
                    row("Obstacle",chosen:mix.challenges.contains(level.obstacle) ? level.obstacle : "none",labels:mix.challenges) { mix.apply(.obstacle($0)) }
                }
                Divider()
            }
            row("Treasure",chosen:level.reward,labels:StudioRules.rewards) {mix.apply(.reward($0))}
        }.padding(.horizontal,12).background(.white,in:RoundedRectangle(cornerRadius:18))
        if !StudioEngine.classic.contains(level.engine) {
            Text("The goal changes the game challenge. It never changes the number of words to practice.")
                .font(.footnote).fixedSize(horizontal:false,vertical:true)
        }
    }
    private func row(_ label:String,chosen:String,labels:[String],perform:@escaping (String)->Void)->some View {
        Menu {
            ForEach(labels,id:\.self) { item in
                Button { perform(item) } label: {
                    if chosen==item { Label(StudioMaker.name(item),systemImage:"checkmark") }
                    else { Text(StudioMaker.name(item)) }
                }
            }
        } label: {
            HStack {
                Text(label)
                Spacer()
                Text(StudioMaker.name(chosen)).fontWeight(.semibold).foregroundStyle(teal)
                Image(systemName:"chevron.down").font(.caption)
            }.frame(minHeight:48).contentShape(Rectangle())
        }.accessibilityLabel(label).accessibilityValue(StudioMaker.name(chosen))
    }
}
#endif
