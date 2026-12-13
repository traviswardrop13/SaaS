import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct OriginalPromptTicket: Identifiable {
    let id=UUID()
    let brief: StudioOriginalBrief
    let text:String
}

@MainActor struct OriginalIdeaPanel: View {
    @ObservedObject var desk:OriginalSession
    @State private var browsing=false
    @State private var journey=false
    @State private var imagining=false
    private var soundKeys:[String] {StudioCatalog.shared.words.keys.sorted()}
    var body:some View {
        VStack(alignment:.leading,spacing:13) {
            Text("Create from scratch").font(.system(size:22,weight:.heavy,design:.rounded))
            DeskAction(title:"Imagine a game or book",icon:"sparkles",warm:true) { imagining=true }
                .sheet(isPresented:$imagining){
                    StudioImagineView(access:.init(sounds:soundKeys,books:soundKeys,profileLabel:""),
                        initialSound:desk.nextSound) { item in
                            guard let m=StudioOriginal.manuscript(item) else {return false}
                            desk.load(OriginalDocument(kind:item.kind,sound:item.sound,
                                length:item.steps.count,manuscript:m),origin:"Imagine")
                            return true
                        }
                }
            DeskAction(title:"My adventure",icon:"map.fill",warm:true) { journey=true }
                .sheet(isPresented:$journey) {
                    StudioJourneyView(storage:.mac,choices:soundKeys,initialSound:desk.nextSound,
                        label:"",available:[desk.project.compile()].compactMap{$0},
                        edit:{ activity in
                            if let m=StudioOriginal.manuscript(activity){
                                desk.load(OriginalDocument(kind:activity.kind,sound:activity.sound,
                                    length:activity.steps.count,manuscript:m),origin:"Adventure")
                            }
                        }, compose:{ request in
                            desk.revision=false
                            desk.nextKind=request.kind;desk.nextLength=request.length
                            desk.nextSound=request.sound;desk.message=request.idea
                            desk.panel = .idea
                        })
                }
            Picker("Project",selection:$desk.revision) {
                Text("New project").tag(false)
                Text("Revise this one").tag(true)
            }.pickerStyle(.segmented).labelsHidden().colorScheme(.dark).controlSize(.large)
            if desk.revision {
                Text("Start from “\(desk.title)”. Include the current text and scene rules when you copy your request.")
                    .fixedSize(horizontal:false,vertical:true)
            } else {
                Picker("Make a",selection:$desk.nextKind) {
                    Text("Game").tag("game"); Text("Storybook").tag("book")
                }.pickerStyle(.segmented).labelsHidden().controlSize(.large).colorScheme(.dark)
                HStack {
                    Picker("Sound",selection:$desk.nextSound) {
                        ForEach(soundKeys,id:\.self) { Text($0).tag($0) }
                    }
                    Picker(desk.nextKind=="book" ? "Pages":"Turns",selection:$desk.nextLength) {
                        ForEach([4,6],id:\.self) { Text(String($0)).tag($0) }
                    }
                }.colorScheme(.dark).controlSize(.large)
            }
            Text(desk.revision ? "What should change?" : "What do you imagine?").font(.headline)
            TextField(desk.revision ? "Give the fox a lantern. Make the light change when we tap it." : desk.nextKind=="book" ?
                "A cloud forgets how to rain. Give it two ways to help a tiny garden." :
                "Drag the moon into a boat. Tap three fireflies to light the way home.",
                text:Binding(get:{desk.message},set:{desk.message=String($0.prefix(600))}),axis:.vertical)
                .lineLimit(3...7).font(.system(size:15,weight:.medium,design:.rounded))
                .textFieldStyle(.plain).foregroundStyle(DeskInk.navy).padding(12).background(.white,in:RoundedRectangle(cornerRadius:13))
                .accessibilityLabel("Creative idea")
            Text("Describe interests or imaginary characters. Omit names, locations and personal details.").font(.callout)
                .fixedSize(horizontal:false,vertical:true)
            DeskAction(title:"Review AI request",icon:"sparkles",warm:true,action:desk.beginPrompt)
                .disabled(desk.message.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
            Text("This Mac preview works offline. Copy the request to your own AI tool and bring its answer back here. That tool may charge for use.")
                .font(.callout).foregroundStyle(.white.opacity(0.82)).fixedSize(horizontal:false,vertical:true)
            if !desk.revision {
                DeskAction(title:"Build by hand",icon:"pencil.and.outline") {
                    desk.load(.blank(kind:desk.nextKind,sound:desk.nextSound,length:desk.nextLength),origin:"Blank project")
                }
            }
            Divider().overlay(.white.opacity(0.2))
            DeskAction(title:"Browse 50 projects",icon:"square.grid.2x2.fill",warm:true) {
                browsing=true
            }.sheet(isPresented:$browsing) {
                StudioShowcase { entry in
                    let f=entry.brief
                    desk.load(OriginalDocument(kind:f.kind,sound:f.sound,length:f.length,manuscript:entry.manuscript),origin:"Example")
                }
            }
            if !desk.samples.isEmpty {
                Text("Explore a working example").font(.headline)
                ForEach(desk.samples) { item in
                    Button { desk.sample(item.id) } label: {
                        HStack(spacing:10) {
                            Image(systemName:item.kind=="book" ? "book.fill" : "gamecontroller.fill")
                                .foregroundStyle(SonaPalette.yellow).frame(width:23)
                            Text(verbatim:item.title).font(.headline).multilineTextAlignment(.leading)
                            Spacer()
                            Image(systemName:"chevron.right").font(.caption)
                        }.padding(.vertical,6).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
            DeskAction(title:"Open project or draft",icon:"folder",action:desk.open)
            Text("Looking for the sample week? Choose Guided activities below.")
                .font(.callout).foregroundStyle(.white.opacity(0.82))
        }.padding(.horizontal,2).padding(.bottom,10).frame(maxWidth:.infinity,alignment:.leading)
    }
}

@MainActor struct OriginalPromptSheet:View {
    @ObservedObject var desk:OriginalSession
    let ticket:OriginalPromptTicket
    @State private var answer=""
    @State private var message=""
    @State private var approved=false
    @State private var copied=false
    @State private var step=0
    @Environment(\.dismiss) private var dismiss

    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Text(step==0 ? "Review your request" : "Bring your draft into Sona")
                    .font(.system(size:24,weight:.heavy,design:.rounded))
                Spacer()
                Button("Cancel"){dismiss()}.keyboardShortcut(.cancelAction)
            }
            Picker("Step",selection:$step) {
                Text("1   ·   Request").tag(0)
                Text("2   ·   AI response").tag(1)
            }.pickerStyle(.segmented).labelsHidden().controlSize(.large)
            if step==0 {
                Text("Read this first. It includes your idea, practice words, the scene language and any previous draft. Nothing is sent automatically.")
                ScrollView {
                    Text(verbatim:ticket.text).font(.system(size:12,design:.monospaced))
                        .textSelection(.enabled).fixedSize(horizontal:false,vertical:true).padding(12)
                        .frame(maxWidth:.infinity,alignment:.leading)
                }.background(.white,in:RoundedRectangle(cornerRadius:14))
                Toggle("I reviewed the request and removed personal information.",isOn:$approved)
                Text("Pasting into an external AI tool shares the request with that provider. Its pricing and privacy terms apply.")
                    .font(.callout).foregroundStyle(SonaPalette.muted)
                HStack {
                    Button("Save request as text…",action:saveRequest).disabled(!approved)
                    Spacer()
                    Button(copied ? "Copy again":"Copy request") {
                        let board=NSPasteboard.general
                        board.clearContents()
                        copied=board.setString(ticket.text,forType:.string)
                        message=copied ? "" : "Couldn’t copy. Try saving the request as text."
                        if copied {step=1}
                    }.buttonStyle(.borderedProminent).disabled(!approved)
                }.controlSize(.large)
            } else {
                Text(copied ? "Request copied. Paste it into your AI tool. Then copy its complete JSON answer into the box below." :
                        "Paste the complete JSON answer from the AI tool that processed your request.")
                TextEditor(text:Binding(get:{answer},set:{value in
                    if value.utf8.count>OriginalDocument.limit {message="The response is over 128 KB.";answer=""}
                    else {answer=value;message=""}
                })).font(.system(size:13,design:.monospaced)).scrollContentBackground(.hidden)
                    .padding(10).background(.white,in:RoundedRectangle(cornerRadius:14))
                    .accessibilityLabel("Paste the full JSON response")
                Text("Sona checks each scene before opening it. Review the story, instructions and every branch before sharing with a child.")
                    .font(.callout).foregroundStyle(SonaPalette.muted)
                HStack {
                    Button("Back to request"){step=0}
                    Spacer()
                    Button("Check and open draft",action:receive)
                        .buttonStyle(.borderedProminent).disabled(answer.isEmpty)
                }.controlSize(.large)
            }
            if !message.isEmpty {Text(message).font(.headline).foregroundStyle(DeskInk.sea).textSelection(.enabled)}
        }.padding(25).frame(width:650,height:570).foregroundStyle(DeskInk.navy)
        .background(SonaPalette.paper).tint(DeskInk.sea)
    }
    private func receive() {
        do {
            let result=try OriginalDocument.fromReply(answer,for:ticket.brief)
            desk.load(result,origin:"AI import")
            dismiss()
        } catch {
            message=(error as? OriginalDocument.Failure)?.errorDescription ?? "Check the JSON and try again."
        }
    }
    private func saveRequest() {
        guard approved else {return}
        let panel=NSSavePanel()
        panel.nameFieldStringValue="Sona creative request.txt"
        panel.allowedContentTypes=[.plainText]
        guard panel.runModal() == .OK,let url=panel.url else {return}
        do {
            try Data(ticket.text.utf8).write(to:url,options:.atomic)
            message="Request saved. Paste it into your AI tool, then return to AI response."
        } catch { message="Couldn’t save the request." }
    }
}

struct OriginalReference:View {
    @Environment(\.dismiss) private var dismiss
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Text("Create from scratch").font(.system(size:24,weight:.heavy,design:.rounded))
                Spacer()
                Button("Done"){dismiss()}.keyboardShortcut(.defaultAction)
            }
            ScrollView {
                VStack(alignment:.leading,spacing:15) {
                    Group {
                        Text("Build a game by hand").font(.title3.bold())
                        Text("In Idea, choose Game and Build by hand. Title your project and write a line for each turn with its suggested word. In Design, add two objects. Drag them on the stage. Add a hint and a rule, such as dragging one onto the other to win. Choose Play to test.")
                        Text("The next turns start with the same rules. Change a turn to give it its own gameplay. A full game needs two different boards. To design an original character, select an object and choose Draw. Layer shapes, change their colors and change the order.")
                        Text("Write a book").font(.title3.bold())
                        Text("Write the shared opening, then name two choices. On page two choose a path. The path switch lets you edit both endings. Every page needs its own scene with at least one object. Write different final lines.")
                        Text("Save your work").font(.title3.bold())
                        Text("Save exports a checked project. If the work is incomplete, you can save a draft instead. Reopen a draft with Open project. Your AI request and undo history stay out of both files.")
                        Text("Write rules in Code").font(.title3.bold())
                        Text("One command per line. Start with the sky and ground colors. Put objects on the stage with positions from zero to one hundred. Give each a size from six to forty. After the objects, draw optional shapes. Books end there.")
                    }
                    Text(verbatim:"""
                    scene 213552 419C91
                    put bee 🐝 20 50 18 bob
                    put bloom 🌻 79 60 22 still
                    draw bee oval FFBC3C 50 50 43 32
                    draw bee rect 1B2845 36 20 10 60
                    draw bee oval 1B2845 74 44 5 6
                    var pollen 0
                    say Tap the flower then carry the bee over!
                    on tap bloom if pollen = 0 -> set pollen 1; fx bloom pulse; score 1; say Bring the bee!
                    on drop bee bloom if pollen = 1 -> move bee 76 28; icon bloom 🍯; score 2; say Honey!; win
                    """).font(.system(size:13,design:.monospaced)).textSelection(.enabled)
                    .padding(12).background(.white,in:RoundedRectangle(cornerRadius:12))
                    Text("Games can use tap, drop and swipe. The first matching rule runs. Combine conditions with “and”. Use variables to remember earlier moves. Declare them before the hint. A win must be possible in sixteen moves or fewer.")
                    Text("Try move, shift, swap, icon, size, fx, show, hide, sky, ground, score, set, add, say and win. The action paint bee 1 70D8BE recolors the first layer of the bee. Layers count from one in drawing order. Use short English text and original characters. Never include names, personal details or links.")
                    Text("To revise with another AI, choose Idea and Revise this one. You can inspect the entire request first. Only copy it to a provider you trust.")
                }.frame(maxWidth:.infinity,alignment:.leading).padding(.trailing,12)
                .font(.system(size:15,design:.rounded)).lineSpacing(3).fixedSize(horizontal:false,vertical:true)
            }
        }.padding(26).frame(width:635,height:570).foregroundStyle(DeskInk.navy).background(SonaPalette.paper)
    }
}
