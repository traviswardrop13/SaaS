#if DEBUG || SONA_STUDIO
import SwiftUI

/// Grown-up review between the creative planning and generation steps.
/// Choosing a proposal updates controls. Creating is still a separate tap.
@MainActor struct StudioPlanPreview: View {
    let original:StudioBrief
    let useAI:Bool
    let apply:(StudioBrief)->Void
    @Environment(\.dismiss) private var dismiss
    @State private var turn = 0
    @State private var idea:StudioBrief?
    @State private var directed = false
    @State private var ready = false
    @State private var sample:StudioActivity?

    var body:some View {
        NavigationView {
            ScrollView {
                VStack(alignment:.leading,spacing:16) {
                    if let idea, let sample {
                        StudioIllustration(activity:sample,index:0)
                            .frame(height:198).clipShape(RoundedRectangle(cornerRadius:20))
                        Label(directed ? "On-device AI suggestion" : "Guided suggestion",systemImage:"sparkles")
                            .font(.subheadline.bold()).foregroundStyle(StudioEditorInk.teal)
                        Text(sample.title).font(.system(.title,design:.rounded).weight(.heavy))
                        Text(idea.interests.map(\.capitalized).joined(separator:" · ")).font(.headline)
                        Text("\(StudioMaker.name(sample.worldDesign.mission)) with the \(StudioMaker.name(sample.buddy).lowercased()). Keep practicing the \(idea.sound) sound.")
                        VStack(alignment:.leading,spacing:10) {
                            ForEach(sample.steps.indices,id:\.self) { i in
                                HStack(spacing:10) {
                                    StudioIllustration(activity:sample,index:i).frame(width:80,height:62)
                                    Label(sample.station(i).name,systemImage:sample.station(i).icon)
                                        .font(.system(.body,design:.rounded).bold())
                                    Spacer()
                                    if i < (original.engines?.count ?? 0) {
                                        Image(systemName:"pin.fill").foregroundStyle(StudioEditorInk.teal)
                                            .accessibilityLabel("From your request")
                                    }
                                }
                            }
                        }.padding().background(.white,in:RoundedRectangle(cornerRadius:22))
                        Text("You can adjust each stop before creating.").font(.subheadline)
                        Button { apply(idea); dismiss() } label: {
                            Label("Use this plan",systemImage:"checkmark").studioPrimary()
                        }.accessibilityIdentifier("studio-apply-suggestion")
                    } else if ready {
                        Text("Try a different theme or choose the games yourself.")
                    } else { ProgressView("Planning a route…").frame(maxWidth:.infinity,minHeight:240) }
                    if ready {
                        Button("Show another idea") { idea=nil; sample=nil; ready=false; turn=(turn+1)%100 }
                            .frame(maxWidth:.infinity,minHeight:44).font(.headline)
                    }
                }.padding(20).frame(maxWidth:620).frame(maxWidth:.infinity)
            }
            .background(StudioEditorInk.paper.ignoresSafeArea())
            .navigationTitle("A world to try").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement:.cancellationAction) { Button("Cancel") { dismiss() } } }
            .task(id:turn) {
                let suggestion=await StudioPlanSuggestion.suggest(original,round:turn,useAI:useAI)
                guard !Task.isCancelled else { return }
                if let (plan,ai)=suggestion {
                    let check=StudioSamples.make(plan)
                    if check.isValid { idea=plan; sample=check; directed=ai }
                }
                ready=true
            }
        }.navigationViewStyle(.stack).tint(StudioEditorInk.teal)
    }
}
#endif
