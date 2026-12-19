#if DEBUG || SONA_STUDIO
import SwiftUI

private typealias Ink = StudioEditorInk

/// A request is never launched by typing, dictating, trying a game or saving.
@MainActor struct StudioOriginalEditor: View {
    @ObservedObject var project: StudioOriginalDocument
    @ObservedObject var purchase: StudioPurchase
    @ObservedObject var dictation: StudioDictation
    let choices: [String]
    let defaultSound: String
    let privateLabel: String
    let focus: StudioFocus
    let saved: [StudioActivity]
    let checkSound: @MainActor (String) async throws -> Bool
    let create: @MainActor (StudioOriginalBrief,String) async throws -> StudioOriginalBuild
    let save: @MainActor (StudioActivity) throws -> Void
    let moveTo: @MainActor (String) -> Void
    let useGuided: (@MainActor (StudioOriginalBrief) -> Void)?

    #if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
    @Environment(\.studioPassport) private var journeyOwner
    @State private var traveling=false
    @State private var imagining=false
    #endif
    @Environment(\.studioCatalogSession) private var catalogSession
    @FocusState private var typing: Bool
    @State private var approval: Approval?
    @State private var confirmReset = false
    @State private var inferredFormat: String?
    @State private var sending = false
    @State private var onDevice = false
    #if DEBUG && !SONA_STUDIO_SALES
    @State private var browsing=false
    @State private var examples = [StudioOriginalDocument.Sample]()
    @State private var rules: StudioLocalRules?
    #endif

    private struct Approval: Identifiable {
        let id = UUID()
        let request: StudioOriginalBrief
        let reviewed: StudioOriginalBrief
    }

    private enum Writer { case online, apple, builder }
    private enum PrimaryAction { case review, apple, builder }

    private var draft: StudioActivity? { project.current }
    private var sound: String { project.selected(defaultSound,choices:choices) }
    private var kind: String { draft?.kind ?? project.kind }
    private var book: Bool { kind == "book" }
    private var editing: Bool { !project.busy && !dictation.busy }
    private var compatible: Bool {
        guard choices.contains(sound), focus.allowsCreation(kind:kind,sound:sound) else { return false }
        // A previously saved book can predate a new homework word list.
        if let draft, book, !focus.assignedWords.isEmpty { return focus.shows(draft) }
        return true
    }
    // StoreKit and family grants are resolved in StudioPurchase. The local
    // simulator is allowed to build, but never has an online transaction.
    private var paid: Bool { purchase.unlocked }

    private var appleReady: Bool {
        #if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
        return paid && StudioJourneyLocalWriter.available
        #else
        return false
        #endif
    }

    private var builderOnly: Bool {
        paid && !purchase.onlineReady && (!appleReady || (draft != nil && project.revisionIndex == nil))
    }

    private var canReview: Bool {
        guard paid else { return false }
        if purchase.onlineReady { return true }
        #if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
        if draft == nil { return project.length == 4 && project.revisionIndex == nil }
        return project.revisionIndex == nil ? project.versions.last?.offlinePlan != nil : appleReady
        #else
        return false
        #endif
    }

    #if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
    private func imagine(_ context:StudioPassportContext) -> some View {
        let games=choices.filter{focus.allowsCreation(kind:"game",sound:$0)}
        let books=games.filter{focus.allowsCreation(kind:"book",sound:$0)}
        return Button {
            typing=false
            imagining=true
        } label:{
            HStack(spacing:12) {
                Image(systemName:"sparkles").font(.title2)
                VStack(alignment:.leading,spacing:3) {
                    Text("Offline builder").font(.system(.headline,design:.rounded))
                    Text("Mix characters, settings and moves without an internet connection.").font(.footnote).fixedSize(horizontal:false,vertical:true)
                }
                Spacer(minLength:0)
                Image(systemName:"chevron.right")
            }.foregroundColor(JourneyInkPalette.night).padding(16)
                .background(JourneyInkPalette.sun,in:RoundedRectangle(cornerRadius:19))
        }.buttonStyle(.plain).disabled(!editing || games.isEmpty).accessibilityIdentifier("open-imagine")
        .sheet(isPresented:$imagining) {
            let owner=context.owner
            StudioImagineView(acceptDraft: { draft in
                let item = draft.item
                guard context.library.context?.owner==owner,editing,choices.contains(item.sound),
                      focus.allowsCreation(kind:item.kind,sound:item.sound) else {return false}
                #if SONA_STUDIO_SALES
                guard paid else {return false}
                #endif
                project.open(item, source:.manual, offlinePlan:draft.plan)
                return project.current?.id==item.id
            }, access:.init(sounds:games,books:books,profileLabel:privateLabel, saved:saved,
                            assignedWords:focus.assignedWords), initialSound:sound)
            .id(owner.file)
        }
    }
    #endif

    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            if let activity = draft {
                revisionBar(activity).id(catalogSession == nil ? "original-revision" : "studio-mode")
                StudioOriginalReview(project:project,activity:activity,moveTo:moveTo)
                    .id(activity.id).disabled(!editing)
                saveButton(activity).id("original-save-area")
            } else {
                if let start = catalogSession?.start {
                    catalogIntroduction(start).id("studio-mode")
                } else {
                    introduction
                    #if DEBUG && !SONA_STUDIO_SALES
                    exampleShelf
                    #endif
                }
                settings.disabled(!editing)
            }
            if !compatible {
                Label(sound.isEmpty ? "Choose a supported sound to start. Studio uses words that begin with the sound." :
                      book ? "This book needs beginning sounds and matching words. Try a game for this practice plan." :
                      "Choose an active practice sound.",systemImage:"info.circle")
                    .font(.callout).fixedSize(horizontal:false,vertical:true)
            }
            if project.busy { waiting.id("original-wait") }
            if let error = project.error {
                Label(error,systemImage:"exclamationmark.circle.fill")
                    .foregroundStyle(Ink.error)
                    .fixedSize(horizontal:false,vertical:true)
                    .accessibilityIdentifier("original-error").id("original-status")
            }
            if !project.busy {
                composer
                if draft == nil, let useGuided, compatible, !project.idea.isEmpty,
                   project.idea.count <= 500, catalogSession == nil {
                    Button {
                        typing = false
                        do { useGuided(try checkedRequest()) }
                        catch { project.error = error.localizedDescription }
                    } label: {
                        Label("Use this idea in Guided", systemImage:"slider.horizontal.3")
                            .font(.subheadline.bold()).frame(minHeight:44)
                    }
                    .disabled(!editing)
                    .accessibilityIdentifier("original-open-guided")
                }
            }
            #if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
            if catalogSession == nil, let context=journeyOwner,context.library.context?.owner==context.owner, !project.busy {
                Divider()
                Text("More ways to create").font(.headline).frame(maxWidth:.infinity,alignment:.leading)
                #if SONA_STUDIO_SALES
                if paid { imagine(context) }
                #else
                imagine(context)
                #endif
                Button {
                    typing=false
                    traveling=true
                } label: {
                    HStack(spacing:12){
                        Image(systemName:"map.fill").font(.title2).foregroundColor(.yellow)
                        VStack(alignment:.leading,spacing:2) {
                            Text("My adventure").font(.system(.headline,design:.rounded))
                            Text("Draw a hero, play and add chapters.").font(.footnote).fixedSize(horizontal:false,vertical:true)
                        }
                        Spacer()
                        Image(systemName:"chevron.right")
                    }.foregroundColor(.white).padding(16)
                    .background(Color(red:0.11,green:0.19,blue:0.36),in:RoundedRectangle(cornerRadius:19))
                }.buttonStyle(.plain).disabled(!editing).accessibilityIdentifier("open-journey")
                .sheet(isPresented:$traveling) {
                    let owner=context.owner
                    let library=context.library
                    let remember=library.passport.remembers
                    StudioJourneyView(storage:JourneyStorage(remembers:remember,
                        read:{try library.readJourney(owner:owner)},
                        write:{ bytes in try library.writeJourney(bytes,owner:owner) }),
                        choices:choices,initialSound:sound,label:privateLabel,
                        available:([draft].compactMap{$0}+saved).filter(\.isOriginal),
                        edit:{ item in
                            guard library.context?.owner==owner else {return}
                            project.open(item,source:.manual)
                        },
                        compose:{ brief in
                            guard library.context?.owner==owner,project.current==nil else {return}
                            project.kind=brief.kind;project.sound=brief.sound;project.length=brief.length
                            project.idea=brief.idea
                        }, canCompose:draft==nil,bookSounds:choices.filter {focus.allowsCreation(kind:"book",sound:$0)})
                        .id(owner.file)
                }
            }
            #endif
            #if DEBUG && !SONA_STUDIO_SALES
            StudioOriginalFiles(project:project,kind:kind,sound:sound,length:draft?.steps.count ?? project.length,
                                privateLabel:privateLabel,session:project.tokenForReset)
                .disabled(!editing)
                .id(project.tokenForReset)
            localEditor
            #endif
        }
        .privacySensitive()
        .sheet(item:$approval) { checked in
            OriginalApproval(request:checked.reviewed, purchase:purchase,
                             writeHere:localAction(checked.request), buildOffline:builderAction(checked.request),
                             offerTheme:checked.request.previous == nil && checked.request.idea == catalogSession?.start.idea,
                             cancel:{ approval=nil }) {
                approval=nil
                send(checked.request, using: .online, reviewed:checked.reviewed)
            }
            .id(checked.id)
        }
        .confirmationDialog("Start over? Unsaved changes will be lost.",isPresented:$confirmReset,titleVisibility:.visible) {
            Button("Start over",role:.destructive) { project.clear(); moveTo("studio-mode") }
            Button("Keep editing",role:.cancel) {}
        }
        .onChange(of:project.current?.id) { _ in
            typing = false
            moveTo(project.current == nil || catalogSession != nil ? "studio-mode" : "original-revision")
        }
        .onChange(of:typing) { if $0 { moveTo("original-compose") } }
        .onChange(of:project.idea) { direction in
            guard draft == nil, catalogSession == nil else { return }
            let hint = StudioCatalogIdeas.formatHint(in: direction)
            defer { inferredFormat = hint }
            if let hint, hint != inferredFormat, focus.allowsCreation(kind: hint, sound: sound) {
                project.kind = hint
            }
        }
        .onChange(of:project.busy) { busy in
            if busy { moveTo("original-wait") }
            else { sending = false; onDevice = false }
        }
        .onChange(of:project.error) { message in
            if message != nil { moveTo("original-status") }
        }
        .onChange(of:project.tokenForReset) { _ in
            approval=nil
            #if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
            traveling=false
            imagining=false
            #endif
            #if DEBUG && !SONA_STUDIO_SALES
            rules=nil
            browsing=false
            #endif
        }
        #if DEBUG && !SONA_STUDIO_SALES
        .task { if examples.isEmpty { examples=StudioOriginalDocument.samples() } }
        .sheet(isPresented:$browsing) {
            StudioShowcase { entry in
                guard editing,project.current==nil,
                      let item=StudioOriginal.compile(entry.brief,entry.manuscript) else {return}
                project.open(item,source:.sample)
            }
        }
        .sheet(item:$rules) { spec in
            StudioLocalRulesEditor(spec:spec) { item in
                rules=nil
                if let item { project.open(item,source:.manual) }
            }
        }
        #endif
    }

    private func catalogIntroduction(_ start: StudioCatalogStart) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(book ? "New storybook" : "New game", systemImage: book ? "book.fill" : "gamecontroller.fill")
                .font(.system(.subheadline, design: .rounded).bold())
            Text("Inspired by \(start.title)")
                .font(.system(.title2, design: .rounded).weight(.heavy))
                .accessibilityAddTraits(.isHeader)
            Text(book ? "Change the characters or setting. Read both endings before saving your own book." :
                "Change the theme or the challenge. Try each round before saving your own game.")
            Text("The original stays on your shelf.").font(.footnote.bold())
        }
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(.white).padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Ink.ink, in: RoundedRectangle(cornerRadius: 22))
        .accessibilityIdentifier("studio-catalog-intro")
    }

    private var introduction: some View {
        VStack(alignment:.leading,spacing:10) {
            Text(book ? "What’s the story?" : "How should the game work?")
                .font(.system(.title2,design:.rounded).weight(.heavy))
                .fixedSize(horizontal:false,vertical:true)
                .accessibilityAddTraits(.isHeader)
            Text(book ? "Tell us what your child loves and give the hero a choice. Read both endings, then ask for changes." :
                 "Start with something your child loves. Describe a challenge, try each round and ask for changes.")
                .font(.system(.body,design:.rounded))
                .fixedSize(horizontal:false,vertical:true)
        }
        .foregroundStyle(.white)
        .padding(16)
        .frame(maxWidth:.infinity,alignment:.leading)
        .background(LinearGradient(colors:[Color(red:0.09,green:0.15,blue:0.31),
                                           Color(red:0.12,green:0.28,blue:0.39)],
                                   startPoint:.topLeading,endPoint:.bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius:24,style:.continuous))
    }

    private func select(kind newKind: String, sound newSound: String) {
        project.kind = newKind
        project.sound = newSound
        project.error = nil
    }

    private var settings: some View {
        VStack(alignment:.leading,spacing:10) {
            if let start = catalogSession?.start {
                Label("Practice sound · \(start.focus.sound)", systemImage: "waveform")
                    .font(.headline).foregroundStyle(Ink.ink)
            } else {
                Picker("Make a",selection:Binding(get:{project.kind}, set:{ select(kind:$0, sound:sound) })) {
                    Text("Game").tag("game")
                    Text("Storybook").tag("book")
                }.pickerStyle(.segmented).accessibilityIdentifier("original-kind")
                HStack {
                    Text("Sound").font(.headline)
                    Spacer()
                    Menu {
                        ForEach(choices,id:\.self) { value in
                            Button(value) { select(kind:kind, sound:value) }
                        }
                    } label: {
                        Label(sound.isEmpty ? "Choose" : sound,systemImage:"waveform").font(.headline)
                            .padding(.horizontal,14).frame(minHeight:44).background(Ink.mint,in:Capsule())
                    }.accessibilityIdentifier("original-sound")
                }
            }
            if purchase.onlineReady || project.length != 4 {
                Picker("Length",selection:$project.length) {
                    ForEach([4,6],id:\.self) { count in
                        Text(book ? "\(count) pages per path" : "\(count) rounds").tag(count)
                    }
                }.pickerStyle(.segmented)
            } else {
                Label(book ? "4 pages per path" : "A 4-step puzzle adventure", systemImage:"rectangle.stack")
                    .font(.subheadline.bold())
            }
            if book {
                Text("A choice after page two leads to different scenes and endings.")
                    .font(.footnote).foregroundStyle(Ink.muted)
                    .fixedSize(horizontal:false,vertical:true)
            }
        }.padding(14).background(.white,in:RoundedRectangle(cornerRadius:18))
    }

    @ViewBuilder private var scopePicker:some View {
        if let draft {
            Picker("Change",selection:$project.revisionIndex) {
                Text("Whole project").tag(nil as Int?)
                ForEach(project.pages.indices,id:\.self) { i in
                    let path = i>=draft.steps.count
                    let branch = path ? draft.fork?.right : draft.fork?.left
                    let number = path ? i-draft.steps.count+3 : i+1
                    let unit = book ? "Page" : "Round"
                    let suffix = i>=2 && book ? " · "+(branch ?? "") : ""
                    Text("\(unit) \(number)\(suffix) · \(project.pages[i].word)").tag(Optional(i))
                }
            }.pickerStyle(.menu).disabled(!editing).accessibilityIdentifier("original-scope")
            if project.revisionIndex != nil {
                Label("Only this scene can change. The title, choices and other scenes are locked.",systemImage:"lock.fill")
                    .font(.footnote).foregroundColor(Ink.teal).fixedSize(horizontal:false,vertical:true)
            }
        }
    }

    private var composer: some View {
        VStack(alignment:.leading,spacing:10) {
            Text(draft == nil ? "Describe your idea" : "What should change?")
                .font(.system(.title3,design:.rounded).bold())
                .accessibilityAddTraits(.isHeader)
            scopePicker
            WriterAvailability(purchase:purchase)
            if canReview {
                if purchase.onlineReady {
                    Label("Online writer ready. Review your idea before sharing it.", systemImage:"sparkles")
                        .font(.footnote).foregroundStyle(Ink.teal)
                } else if appleReady && (draft == nil ? project.length == 4 : project.revisionIndex != nil) {
                    Label("Apple Intelligence can write this on your device.", systemImage:"sparkles")
                        .font(.footnote).foregroundStyle(Ink.muted)
                } else if builderOnly {
                    Label(book ? "Offline builder · Choose characters, a place and a rescue, race, mystery or party." :
                              "Offline builder · Choose characters, a place and moves like tapping, dragging, swiping or painting.",
                          systemImage:"sparkles").font(.footnote).foregroundStyle(Ink.muted)
                        .fixedSize(horizontal:false,vertical:true)
                }
                ideaField
            } else {
                if draft == nil {
                    Text("Choose a length of 4 to create on this device.")
                } else if project.revisionIndex == nil && appleReady {
                    Text("Choose one \(book ? "page" : "round") above to change it with Apple Intelligence on this device.")
                } else if project.revisionIndex != nil && project.versions.last?.offlinePlan != nil {
                    Text("Select Whole project to keep editing with the offline builder.")
                } else {
                    Text("You can review this draft or start a new project on this device.")
                }
            }
        }.id("original-compose")
    }

    private var example: String {
        if draft != nil { return "Example: “Move the adventure to a castle.”" }
        return book ? "Example: “A book about a puppy who solves a forest mystery.”"
                    : "Example: “A dinosaur race with swipe puzzles.”"
    }

    private var ideaField: some View {
        VStack(alignment:.leading,spacing:10) {
            VStack(spacing:2) {
                ZStack(alignment:.topLeading) {
                    TextEditor(text:$project.idea)
                        .focused($typing)
                        .disabled(!editing)
                        .frame(minHeight:110)
                        .accessibilityLabel(draft == nil ? "Original idea" : "Requested changes")
                        .accessibilityIdentifier("original-idea")
                    if project.idea.isEmpty {
                        Text(book ? "Who is the hero? What choice do they face?" : "What can players touch? How do they win?")
                            .padding(.horizontal,5).padding(.top,8)
                            .foregroundStyle(Ink.muted).allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                HStack(spacing:10) {
                    if dictation.available || dictation.busy {
                        Button {
                            typing=false
                            if dictation.busy { dictation.finish() }
                            else {
                                dictation.start { words in
                                    if words.isEmpty { project.error="I couldn’t hear that. Try again or type the idea." }
                                    else { project.idea += (project.idea.isEmpty ? "" : " ") + words }
                                }
                            }
                        } label: {
                            Label(dictation.busy ? "Finish" : "Dictate", systemImage:dictation.busy ? "stop.fill" : "mic.fill")
                                .font(.callout.bold()).foregroundStyle(dictation.busy ? Ink.error : Ink.teal)
                                .padding(.horizontal,12).frame(minHeight:44).background(Ink.mint,in:Capsule())
                        }.accessibilityLabel(dictation.busy ? "Stop dictation" : "Dictate on this device")
                            .accessibilityIdentifier("original-dictate")
                    }
                    if !dictation.available && !dictation.busy && !typing {
                        Button { typing = true } label: {
                            Label("Type", systemImage:"pencil").frame(minHeight:44)
                        }.font(.callout.bold()).accessibilityLabel("Type your idea")
                        .disabled(!editing)
                    }
                    if typing { Button("Done") { typing=false }.frame(minHeight:44) }
                    Spacer()
                    Text("\(project.idea.utf16.count) / 600").font(.footnote.monospacedDigit())
                        .foregroundStyle(project.idea.utf16.count > 600 ? Ink.error : Ink.muted)
                }
            }
            .padding(12).background(.white,in:RoundedRectangle(cornerRadius:18))
            .overlay(RoundedRectangle(cornerRadius:18).stroke(typing ? Ink.teal : Ink.line,lineWidth:1.5))
            Text(example)
                .font(.subheadline).foregroundStyle(Ink.muted)
                .fixedSize(horizontal:false,vertical:true)
                .accessibilityIdentifier("original-example")
            Label("Use imaginary characters. Leave out names, locations, health details and contact information.",systemImage:"lock.fill")
                .font(.footnote).foregroundStyle(Ink.muted).fixedSize(horizontal:false,vertical:true)
            Button {
                typing = false
                do {
                    let brief = try checkedRequest()
                    switch primaryWriter {
                    case .apple: send(brief, using: .apple)
                    case .builder: send(brief, using: .builder)
                    case .review: approval = Approval(request:brief, reviewed:localBrief(brief))
                    }
                } catch { project.error = error.localizedDescription }
            } label: {
                Label(primaryTitle, systemImage: "sparkles").frame(maxWidth:.infinity)
            }.buttonStyle(StudioAction(fullWidth:true))
                .disabled(submitDisabled)
                .accessibilityIdentifier("original-review-request")
            if primaryWriter == .apple && canBuildLocally {
                Button("Other ways to create") {
                    typing = false
                    do {
                        let brief = try checkedRequest()
                        approval = Approval(request:brief, reviewed:localBrief(brief))
                    }
                    catch { project.error = error.localizedDescription }
                }
                .frame(minHeight:44)
                .disabled(submitDisabled)
                .accessibilityIdentifier("original-more-writers")
            }
        }
    }

    // A local draft never requires a connection or waits for cloud readiness.
    // The online action only opens the disclosure. Sending requires consent.
    private var primaryWriter: PrimaryAction {
        // Review offers every available writer. Keep that action stable
        // while checking the connection, including on Apple AI devices.
        if purchase.onlineReady || purchase.checkingWriter { return .review }
        if appleReady && (draft == nil ? project.length == 4 : project.revisionIndex != nil) { return .apple }
        if canBuildLocally, draft != nil || catalogSession == nil { return .builder }
        return .review
    }
    private var canBuildLocally: Bool {
        if let draft { return draft.steps.count == 4 && project.revisionIndex == nil && project.versions.last?.offlinePlan != nil }
        return project.length == 4
    }
    private var primaryTitle: String {
        switch primaryWriter {
        case .apple: return draft == nil ? "Create with Apple Intelligence" : "Revise with Apple Intelligence"
        case .builder: return draft == nil ? (book ? "Create book offline" : "Create game offline") : "Revise offline"
        case .review: return draft == nil ? "Review idea" : "Review changes"
        }
    }
    private var submitDisabled: Bool {
        !editing || !paid || !compatible || project.idea.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || project.idea.utf16.count > 600
    }

    private func checkedRequest() throws -> StudioOriginalBrief {
        guard paid, editing else { throw StudioFailure.subscription }
        let brief = try project.proposal(defaultSound: defaultSound, choices: choices, privateLabel: privateLabel)
        guard compatible, catalogSession?.isCurrent() != false else { throw StudioOriginalFailure.ineligible }
        guard saved.count < 16 else { throw StudioFailure.full }
        project.error = nil
        return brief
    }

    private func revisionBar(_ item:StudioActivity) -> some View {
        VStack(alignment:.leading,spacing:10) {
            HStack(spacing:12) {
                if project.versions.count>1 {
                    Button { project.undo() } label: { Label("Undo",systemImage:"arrow.uturn.backward") }
                }
                if !project.future.isEmpty {
                    Button { project.redo() } label: { Label("Redo",systemImage:"arrow.uturn.forward") }
                }
                Spacer(minLength:0)
                Button("Start over") { confirmReset=true }
            }.frame(minHeight:44)
            if let version=project.versions.last {
                HStack {
                    let origin = version.source == .server ? "AI draft" : version.source == .device ? "On-device AI" : version.source == .sample ? "Example" : version.source == .manual ? "Local draft" : "Saved original"
                    Text("\(origin) · Version \(version.number) · \(item.sound) sound")
                        .font(.caption.bold()).foregroundStyle(Ink.teal)
                }
            }
            if project.versions.count>1 {
                DisclosureGroup("What changed") {
                    VStack(alignment:.leading,spacing:6) {
                        let diff=project.changes
                        ForEach(diff.indices,id:\.self) { i in Text(verbatim:diff[i]) }
                    }.font(.callout).padding(.top,8).frame(maxWidth:.infinity,alignment:.leading)
                }
            }
            Text(verbatim:item.title).font(.system(.title2,design:.rounded).weight(.heavy))
                .accessibilityAddTraits(.isHeader)
                .fixedSize(horizontal:false,vertical:true)
            if item.play == "script" {
                Text("A \(item.steps.count)-step puzzle adventure").font(.headline)
                Text("Your child solves one puzzle per step, with speech practice along the way.")
                    .font(.subheadline).fixedSize(horizontal:false,vertical:true)
            }
            Text("Preview each \(book ? "page on both paths" : "puzzle") before saving. No microphone or practice credit.")
                .font(.subheadline).fixedSize(horizontal:false,vertical:true)
        }.disabled(!editing)
    }

    private func saveButton(_ item:StudioActivity) -> some View {
        VStack(alignment:.leading,spacing:8) {
            if saved.contains(item) {
                Label("Saved to \(book ? "Books" : "Games") · Made for you",systemImage:"checkmark.circle.fill")
                    .font(.headline).foregroundStyle(Ink.teal)
            } else {
                Button {
                    project.run {
                        guard project.current == item, project.reviewed, compatible else { throw StudioOriginalFailure.ineligible }
                        if item.kind == "game" {
                            let available = try await checkSound(item.sound)
                            try Task.checkCancellation()
                            guard available else { throw StudioOriginalFailure.ineligible }
                        }
                        guard project.current == item && project.reviewed else { throw StudioFailure.changed }
                        #if SONA_STUDIO_SALES
                        guard paid else { throw StudioFailure.subscription }
                        #endif
                        try save(item)
                    }
                } label: {
                    Label("Add to \(book ? "Books" : "Games")",systemImage:"plus")
                        .frame(maxWidth:.infinity)
                }.buttonStyle(StudioAction(fullWidth:true))
                    .disabled(!editing || !project.reviewed || !compatible)
                    .accessibilityIdentifier("original-save")
            }
            if !focus.shows(item) && compatible {
                Text("Choose the \(item.sound) sound and matching practice words to see this activity on the shelf.").font(.footnote)
            }
        }
    }

    private var waiting: some View {
        VStack(alignment:.leading,spacing:8) {
            ProgressView(sending ? (book ? "Writing both story paths…" : "Writing and checking the game…") : "Saving…")
            if sending {
                Text(onDevice ? "Writing on this device. You can stop at any time." :
                    "You can cancel the wait. A request that already reached Sona may still use a generation.")
                    .font(.footnote).foregroundStyle(Ink.muted)
                Button("Cancel") { project.stop() }.frame(minHeight:44)
            }
        }.padding(16).background(.white,in:RoundedRectangle(cornerRadius:16))
    }

    private func localAction(_ brief: StudioOriginalBrief) -> (() -> Void)? {
        #if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
        guard appleReady, StudioJourneyLocalWriter.supports(brief) else { return nil }
        return {
            approval = nil
            send(brief, using: .apple)
        }
        #else
        return nil
        #endif
    }

    private func builderAction(_ brief: StudioOriginalBrief) -> ((String?) -> Void)? {
        #if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
        guard paid, StudioImagineAccess.supports(brief, prior: project.versions.last?.offlinePlan) else { return nil }
        return { theme in
            approval = nil
            send(brief, using: .builder, fallbackTheme:theme)
        }
        #else
        return nil
        #endif
    }

    private func localBrief(_ brief: StudioOriginalBrief) -> StudioOriginalBrief {
        guard brief.previous == nil, brief.length == 4 else { return brief }
        var result = brief
        result.localSet = StudioWordRotation.next(sound:brief.sound, saved:saved, assignedWords:focus.assignedWords, privateLabel:privateLabel)
        return result
    }

    private func send(_ brief:StudioOriginalBrief, using writer: Writer,
                      fallbackTheme: String? = nil, reviewed: StudioOriginalBrief? = nil) {
        typing=false
        let writing = localBrief(brief)
        let proof = writer == .online ? purchase.transaction : nil
        let session = project.tokenForReset
        guard paid, editing, catalogSession?.isCurrent() != false,
              writer != .online || (purchase.onlineReady && proof != nil && reviewed == writing),
              (try? project.proposal(defaultSound:defaultSound,choices:choices,privateLabel:privateLabel)) == brief,
              compatible, saved.count<16 else {
            project.error = paid ? StudioFailure.changed.localizedDescription : StudioFailure.subscription.localizedDescription
            return
        }
        #if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
        guard let owner = journeyOwner, owner.library.context?.owner == owner.owner else {
            project.error = StudioFailure.changed.localizedDescription
            return
        }
        #endif
        onDevice = writer != .online
        sending=true
        project.run {
            do {
                if brief.kind=="game" {
                    let available = try await checkSound(brief.sound)
                    try Task.checkCancellation()
                    guard available else { throw StudioOriginalFailure.ineligible }
                }
                if let proof { try await purchase.confirm(proof) }
                try Task.checkCancellation()
                guard paid else { throw StudioFailure.subscription }
                #if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
                guard owner.library.context?.owner == owner.owner else { throw StudioFailure.changed }
                #endif
                guard session == project.tokenForReset, catalogSession?.isCurrent() != false else { throw StudioFailure.changed }
                let activity: StudioActivity
                var usage: StudioOriginalUsage?
                var offlinePlan: String?
                switch writer {
                case .builder:
                    #if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
                    let access = StudioImagineAccess(sounds: [brief.sound], books: book ? [brief.sound] : [],
                                                     profileLabel: privateLabel)
                    let built = try await access.build(writing, prior: project.versions.last?.offlinePlan,
                                                       fallbackTheme:fallbackTheme)
                    activity = built.item
                    offlinePlan = built.plan
                    #else
                    throw StudioOriginalFailure.disabled
                    #endif
                case .apple:
                    #if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
                    activity = try await StudioJourneyLocalWriter.make(writing, privateLabel: privateLabel)
                    #else
                    throw StudioOriginalFailure.disabled
                    #endif
                case .online:
                    guard let proof, purchase.onlineReady else { throw StudioFailure.subscription }
                    let created=try await create(writing,proof)
                    activity=created.activity
                    usage=created.usage
                }
                try Task.checkCancellation()
                if let proof { try await purchase.confirm(proof) }
                try Task.checkCancellation()
                #if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
                guard owner.library.context?.owner == owner.owner else { throw StudioFailure.changed }
                #endif
                guard paid, writer != .online || purchase.transaction == proof else { throw StudioFailure.subscription }
                guard project.tokenForReset == session else { throw StudioFailure.changed }
                guard (try? project.proposal(defaultSound: defaultSound, choices: choices, privateLabel: privateLabel)) == brief
                else { throw StudioFailure.changed }
                guard catalogSession?.isCurrent() != false else { throw StudioFailure.changed }
                try project.accept(activity, for: writing, privateLabel: privateLabel, usage: usage, offlinePlan: offlinePlan)
            } catch {
                if case StudioFailure.subscription = error { await purchase.refresh() }
                throw error
            }
        }
    }
}

/// An explicit last look at the exact idea and any previous version that
/// would reach the writing service. A swipe down is always a cancellation.
@MainActor private struct OriginalApproval: View {
    let request: StudioOriginalBrief
    @ObservedObject var purchase: StudioPurchase
    private var paid: Bool { purchase.unlocked }
    private var onlineReady: Bool { purchase.onlineReady }
    let writeHere: (() -> Void)?
    let buildOffline: ((String?) -> Void)?
    let offerTheme: Bool
    let cancel: () -> Void
    let send: () -> Void
    // A receipt change or retry requires fresh consent, even if the
    // same review sheet stayed open throughout a foreground refresh.
    @State private var consentID: UUID?
    private var consent: Binding<Bool> {
        Binding(get:{ onlineReady && consentID == purchase.refreshID },
                set:{ consentID = $0 && onlineReady ? purchase.refreshID : nil })
    }
    @State private var themeIndex = 0

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment:.leading,spacing:16) {
                    Label(paid ? "Review your request" : "Preview only",systemImage:"lock.shield.fill")
                        .font(.system(.title2,design:.rounded).bold())
                    Text("\(request.kind == "book" ? "Storybook" : "Game") · \(request.sound) sound · \(request.length) \(request.kind == "book" ? "pages per path" : "rounds")")
                        .font(.headline).foregroundStyle(Ink.teal)
                    if let index=request.pageIndex {
                        Label("Only change \(request.label(index))",systemImage:"lock.fill")
                            .font(.headline)
                    }
                    Text(verbatim:request.idea)
                        .padding(16).frame(maxWidth:.infinity,alignment:.leading)
                        .background(.white,in:RoundedRectangle(cornerRadius:18))
                    let words = StudioOriginal.words(request)
                    if !words.isEmpty {
                        Text("Practice words").font(.headline)
                        Text(words.prefix(request.length).joined(separator:"  ·  "))
                    }
                    if let previous = request.previous {
                        DisclosureGroup("Include “\(previous.title)” for revision") {
                            VStack(alignment:.leading,spacing:12) {
                                if request.kind == "book" {
                                    Text(previous.left + "  /  " + previous.right)
                                }
                                ForEach(previous.pages.indices,id:\.self) { i in
                                    let part=previous.pages[i]
                                    Text(verbatim:part.text)
                                    Text(verbatim:part.script)
                                        .font(.system(.footnote,design:.monospaced))
                                        .fixedSize(horizontal:false,vertical:true)
                                }
                            }.padding(.vertical,10).frame(maxWidth:.infinity,alignment:.leading)
                        }
                    }
                    if paid {
                        WriterAvailability(purchase:purchase)
                        if onlineReady {
                            online
                            if writeHere != nil || buildOffline != nil { Divider() }
                        } else if !purchase.checkingWriter && buildOffline == nil && writeHere == nil {
                            Label("Go back to keep editing.", systemImage:"pencil")
                        }
                        if let writeHere {
                            Button(request.previous == nil ? "Create on this device" : "Revise on this device", action: writeHere)
                                .buttonStyle(StudioAction(fullWidth:true))
                                .accessibilityIdentifier("original-on-device")
                            Text("Apple Intelligence writes on this device. Your idea stays here.")
                                .font(.footnote).foregroundStyle(Ink.muted)
                            if buildOffline != nil { Divider() }
                        }
                        if let buildOffline {
                            if offerTheme {
                                Picker("Backup theme", selection:$themeIndex) {
                                    ForEach(StudioCatalogIdeas.themes.indices, id:\.self) { index in
                                        Text(StudioCatalogIdeas.themes[index].0).tag(index)
                                    }
                                }.pickerStyle(.menu)
                                Text("If the offline builder needs a character or a place, it will use this theme.")
                                    .font(.footnote).foregroundStyle(Ink.muted)
                            }
                            Button(request.previous == nil ? "Build offline" : "Revise offline") {
                                buildOffline(offerTheme ? StudioCatalogIdeas.themes[themeIndex].1 : nil)
                            }.buttonStyle(StudioAction(fullWidth:true))
                                .accessibilityIdentifier("original-build-offline")
                            Text("The offline builder uses a set of characters, settings and actions. Your idea stays on this device.")
                                .font(.footnote).foregroundStyle(Ink.muted)
                        }
                    } else {
                        #if DEBUG && !SONA_STUDIO_SALES
                        StudioPromptHandoff(request:request)
                        #else
                        Label("Restore Sona Premium to create or revise an activity.",systemImage:"lock.fill")
                            .font(.headline)
                        #endif
                    }
                    Button("Back to editing",action:cancel)
                        .font(.headline).frame(maxWidth:.infinity,minHeight:44)
                }.padding(20).privacySensitive()
            }
            .background(Ink.paper.ignoresSafeArea()).foregroundStyle(Ink.ink)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("Cancel",action:cancel) }
            }
        }.navigationViewStyle(.stack).preferredColorScheme(.light)
    }

    @ViewBuilder private var online: some View {
        Text("Create online with Sona").font(.headline)
        Text("Sona shares this idea, your choices, practice words and any version shown above with Anthropic to write your draft. Your child’s profile and recordings stay out of the request.")
        Text("Online requests count toward your creation allowance. Playing a saved activity doesn’t use it.")
        Toggle("I’ve left out personal details and agree to share this request with Anthropic.", isOn:consent)
            .accessibilityIdentifier("original-consent")
        Button(request.previous == nil ? "Send and create" : "Send and revise") {
            guard consent.wrappedValue else { return }
            send()
        }
        .buttonStyle(StudioAction(fullWidth:true))
        .disabled(!consent.wrappedValue)
        .accessibilityIdentifier("original-confirm")
    }
}

@MainActor private struct WriterAvailability: View {
    @ObservedObject var purchase: StudioPurchase

    var body: some View {
        if purchase.checkingWriter {
            HStack {
                ProgressView()
                Text("Checking the online writer…")
            }.font(.footnote).foregroundStyle(Ink.muted)
        } else if purchase.canRetryWriter {
            VStack(alignment:.leading,spacing:0) {
                Text("The online writer is unavailable right now.")
                    .font(.footnote).foregroundStyle(Ink.muted)
                Button("Check again") { Task { await purchase.refresh() } }
                    .font(.subheadline.bold()).frame(minHeight:44)
                    .accessibilityIdentifier("original-retry-writer")
            }
        }
    }
}

@MainActor private struct StudioOriginalReview: View {
    @ObservedObject var project: StudioOriginalDocument
    let activity: StudioActivity
    let moveTo: (String) -> Void
    private var book: Bool { activity.kind == "book" }

    private func label(_ index:Int) -> String {
        guard let branch=activity.fork else { return "Round \(index+1)" }
        if index<2 { return "Page \(index+1)" }
        if index<activity.steps.count { return "\(branch.left) · Page \(index+1)" }
        return "\(branch.right) · Page \(index-activity.steps.count+3)"
    }

    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            ProgressView(value:Double(project.approved.count),total:Double(max(1,project.pages.count)))
                .accessibilityLabel("Draft review")
            Text("\(project.approved.count) of \(project.pages.count) checked")
                .font(.caption.bold()).foregroundStyle(Ink.muted)
            ScrollViewReader { scroller in
                ScrollView(.horizontal,showsIndicators:false) {
                    HStack {
                        ForEach(project.pages.indices,id:\.self) { index in
                            Button { project.page=index } label: {
                                HStack(spacing:4) {
                                    if project.approved.contains(index) {
                                        Image(systemName:"checkmark.circle.fill")
                                    }
                                    Text(project.pages[index].word.capitalized)
                                }
                                .font(.system(.subheadline,design:.rounded).bold())
                                .foregroundStyle(project.page==index ? Color.white : Ink.ink)
                                .padding(.horizontal,14).frame(minHeight:44)
                                .background(project.page==index ? Ink.teal : Ink.mint,in:Capsule())
                            }
                            .buttonStyle(.plain)
                            .id(index)
                            .accessibilityLabel(label(index) + ", " + project.pages[index].word)
                            .accessibilityValue(project.approved.contains(index) ? "Reviewed" : "Needs review")
                            .accessibilityAddTraits(index == project.page ? .isSelected : [])
                        }
                    }
                }.onChange(of:project.page) { value in
                    scroller.scrollTo(value,anchor:.center)
                }
            }
            if project.pages.indices.contains(project.page) {
                let step=project.pages[project.page]
                Text(label(project.page)).font(.headline).foregroundStyle(Ink.teal)
                Text(verbatim:step.text).font(.system(.title3,design:.rounded).bold())
                    .fixedSize(horizontal:false,vertical:true)
                if let source=step.script {
                    StudioScriptBoard(source:source,book:book,onReady:{ _ in })
                        .id(project.page)
                        .accessibilityIdentifier("original-board")
                    #if DEBUG && !SONA_STUDIO_SALES
                    DisclosureGroup(book ? "Scene directions" : "How this round works") {
                        Text(verbatim:source)
                            .font(.system(.caption,design:.monospaced))
                            .padding(.vertical,12)
                            .frame(maxWidth:.infinity,alignment:.leading)
                            .fixedSize(horizontal:false,vertical:true)
                    }
                    #endif
                }
            }
            if !project.reviewed {
                let checked = project.approved.contains(project.page)
                Button {
                    project.approve(project.page)
                    if let next = project.nextUnchecked {
                        project.page=next
                        moveTo("original-review")
                    } else { moveTo("original-save-area") }
                } label: {
                    Label(checked ? "Next unchecked" : (project.approved.count+1 == project.pages.count ? "Approve final review" : "Approve and continue"),
                          systemImage:checked ? "arrow.right" : "checkmark")
                        .font(.headline).padding(.horizontal,12).frame(maxWidth:.infinity,minHeight:48)
                        .background(Ink.mint,in:RoundedRectangle(cornerRadius:16))
                }.buttonStyle(.plain)
                    .accessibilityIdentifier("original-approve")
            } else {
                Label("Reviewed every \(book ? "page and ending" : "round")",systemImage:"checkmark.circle.fill")
                    .font(.headline).foregroundStyle(Ink.teal)
            }
        }
        .id("original-review")
        .padding(.vertical,12)
        .padding(.horizontal,10)
        .background(.white,in:RoundedRectangle(cornerRadius:20))
    }
}

#if DEBUG && !SONA_STUDIO_SALES
/// The no-billing review has two honest options when a live writer can't run.
private extension StudioOriginalEditor {
    @ViewBuilder var exampleShelf: some View {
        if !examples.isEmpty {
            VStack(alignment:.leading,spacing:8) {
                Button {
                    typing=false
                    browsing=true
                } label: {
                    Label("Browse 50 projects",systemImage:"square.grid.2x2.fill")
                        .frame(maxWidth:.infinity)
                }.buttonStyle(StudioAction(fullWidth:true)).accessibilityIdentifier("showcase-open")
                Text("Featured examples").font(.system(.headline,design:.rounded))
                Text("These are finished programs. Play, change or replace their rules on this device.")
                    .font(.subheadline).foregroundStyle(Ink.muted)
                    .fixedSize(horizontal:false,vertical:true)
                ScrollView(.horizontal,showsIndicators:false) {
                    HStack(alignment:.top,spacing:12) {
                        ForEach(examples.indices,id:\.self) { i in
                            let entry=examples[i]
                            Button {
                                typing=false
                                guard let item=StudioOriginal.compile(entry.brief,entry.manuscript) else {
                                    project.error=StudioOriginalFailure.response.localizedDescription
                                    return
                                }
                                project.open(item,source:.sample)
                            } label: {
                                VStack(alignment:.leading,spacing:6) {
                                    if let source=entry.manuscript.pages.first?.script {
                                        StudioScriptPoster(source:source,book:entry.brief.kind == "book")
                                            .frame(height:108).allowsHitTesting(false)
                                    }
                                    Text(entry.manuscript.title).font(.headline).fixedSize(horizontal:false,vertical:true)
                                        .padding(.horizontal,12)
                                    Text("\(entry.brief.kind == "book" ? "Storybook" : "Game") · \(entry.brief.sound) sound")
                                        .font(.footnote).foregroundStyle(Ink.teal)
                                        .padding(.horizontal,12).padding(.bottom,12)
                                }
                                .frame(width:192,alignment:.leading)
                                .multilineTextAlignment(.leading)
                                .background(.white)
                                .clipShape(RoundedRectangle(cornerRadius:18))
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("original-example-\(i)")
                        }
                    }
                }
            }.disabled(!editing)
        }
    }

    var localEditor: some View {
        Button {
            typing=false
            let input = StudioOriginalBrief(kind:kind,sound:sound,
                length:draft?.steps.count ?? project.length,idea:"Make a local prototype.")
            let board = draft.flatMap { StudioOriginal.manuscript($0) }
            let fresh = StudioManuscript(title:"", pages:StudioOriginal.words(input).map { _ in
                .init(text:"",script:"")
            }, left:"",right:"")
            rules=StudioLocalRules(brief:input,code:board ?? fresh,index:project.page)
        } label: {
            Label(draft == nil ? "Write it yourself" : (book ? "Edit text and scenes" : "Edit the program"),
                  systemImage:"chevron.left.forwardslash.chevron.right")
                .font(.headline).frame(maxWidth:.infinity,minHeight:48)
        }.disabled(!editing || sound.isEmpty)
            .accessibilityIdentifier("original-local")
    }
}

private struct StudioLocalRules: Identifiable {
    let id = UUID()
    let brief: StudioOriginalBrief
    var code: StudioManuscript
    var index: Int
}

@MainActor private struct StudioLocalRulesEditor: View {
    @State var spec: StudioLocalRules
    let done: (StudioActivity?) -> Void
    @State private var issue: String?
    @State private var preview: String?
    @FocusState private var typing: Bool
    private var book: Bool { spec.brief.kind == "book" }
    private var labels: [String] { StudioOriginal.words(spec.brief) }
    private var index: Int { spec.index }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment:.leading,spacing:14) {
                    Text("Local workshop").font(.title.bold())
                    Text("No AI calls. Write your own \(book ? "scenes" : "rules") or edit a copy. Use only imaginary characters.")
                        .foregroundStyle(Ink.muted)
                    TextField("Title",text:$spec.code.title).font(.headline)
                    if book {
                        TextField("First choice",text:$spec.code.left)
                        TextField("Second choice",text:$spec.code.right)
                    }
                    if labels.count == spec.code.pages.count && labels.indices.contains(index) {
                        part
                    }
                    if let issue {
                        Label(issue,systemImage:"exclamationmark.circle.fill")
                            .font(.callout).foregroundStyle(Ink.error)
                    }
                    Button("Compile a new draft",action:compile)
                        .buttonStyle(StudioAction(fullWidth:true))
                }.padding(16)
            }
            .privacySensitive()
            .background(Ink.paper.ignoresSafeArea()).foregroundStyle(Ink.ink)
            .textFieldStyle(.roundedBorder)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("Cancel") { done(nil) } }
                ToolbarItem(placement:.confirmationAction) {
                    if typing { Button("Done") { typing=false } }
                }
            }
            .onChange(of:spec.index) { _ in preview=nil }
            .onChange(of:spec.code) { _ in issue=nil; preview=nil }
        }.navigationViewStyle(.stack).preferredColorScheme(.light)
    }

    private var part: some View {
        VStack(alignment:.leading,spacing:10) {
            Picker("Edit",selection:$spec.index) {
                ForEach(labels.indices,id:\.self) { i in
                    let second = i>=spec.brief.length
                    let part = second ? "Other path · Page" : book ? "Page" : "Round"
                    Text("\(part) \(second ? i-spec.brief.length+3 : i+1) · \(labels[i])").tag(i)
                }
            }.pickerStyle(.menu)
            Text("Use the word “\(labels[index])” in the sentence.").font(.subheadline.bold())
            TextEditor(text:$spec.code.pages[index].text)
                .focused($typing).frame(height:74).accessibilityLabel("Sentence")
            Text(book ? "Illustration" : "Game program").font(.headline)
            TextEditor(text:$spec.code.pages[index].script)
                .focused($typing)
                .autocapitalization(.none).disableAutocorrection(true)
                .font(.system(.footnote,design:.monospaced))
                .frame(height:220)
                .accessibilityLabel(book ? "Scene commands" : "Game commands")
            programBudget
            HStack {
                Button("Run this scene",action:run).font(.headline).frame(minHeight:44)
                Spacer()
                if index>0 {
                    Button("Copy previous") { spec.code.pages[index].script=spec.code.pages[index-1].script }
                        .frame(minHeight:44)
                }
            }
            if let preview {
                StudioScriptBoard(source:preview,book:book,onReady:{ _ in })
            }
            DisclosureGroup("Writing scenes") {
                VStack(alignment:.leading,spacing:10) {
                    Text("Start with sky and ground colors. Put an object on the stage with its ID, emoji, position and size. Use one command per line.")
                    Text(verbatim:"scene AAD6FF F2DAA8\nput sun 🌞 20 23 22 spin\nput bee 🐝 30 60 20 bob\nput flower 🌻 75 70 21 still")
                        .font(.system(.footnote,design:.monospaced))
                    if book {
                        Text("Give every page a distinct scene. The second path begins after page two.")
                    } else {
                        Text("Give the player a goal. Write rules for taps, drops or swipes. Every round needs a way to win. Make at least two programs different.")
                        Text(verbatim:"say Tap the sun then bring the bee to the flower!\non tap sun -> score 1; fx flower pulse\non drop bee flower if score >= 1 -> icon flower 🍯; say Honey!; win")
                            .font(.system(.footnote,design:.monospaced))
                    }
                }.font(.subheadline).padding(.top,12).fixedSize(horizontal:false,vertical:true)
            }
        }
    }

    private var programBudget: some View {
        let src=spec.code.source(index,book:book)
        let lines=src.replacingOccurrences(of:"\r\n",with:"\n").components(separatedBy:.newlines).count
        let used=spec.code.usedCharacters(book:book)
        let small=spec.code.compacted
        let saved=used-small.usedCharacters(book:book)
        return VStack(alignment:.leading,spacing:4) {
            Text("Scene · \(lines)/80 lines · \(src.utf16.count)/3,200 characters")
                .foregroundColor(lines>80 || src.utf16.count>3200 ? Ink.error : Ink.muted)
            Text("Whole project · \(used)/16,000 characters")
                .foregroundColor(used>16000 ? Ink.error : Ink.muted)
            if saved>0 {
                Button("Remove \(saved) extra characters") { spec.code=small }
                    .frame(minHeight:44).font(.callout.bold())
                Text("Clears extra spaces, empty lines and optional still settings across the project.")
                    .foregroundColor(Ink.muted)
            }
        }.font(.footnote).fixedSize(horizontal:false,vertical:true)
    }

    private func run() {
        typing=false
        let src = spec.code.source(index,book:book)
        if let reason=StudioOriginal.scriptError(src,book:book) {
            issue=reason
        } else if StudioOriginal.start(src,book:book) == nil {
            issue="Check the scene commands."
        } else {
            preview=src
            issue=nil
        }
    }

    private func compile() {
        typing=false
        if let i=spec.code.overBudget(book:book) {
            spec.index=i
            issue="Part \(i+1) takes the project over 16,000 characters. Shorten the program or remove optional settings."
            return
        }
        for (i,part) in spec.code.pages.enumerated() {
            if let reason=StudioOriginal.scriptError(spec.code.source(i,book:book),book:book) {
                spec.index=i
                issue="Part \(i+1). " + reason
                return
            }
            if !labels.indices.contains(i) || !part.text.lowercased().split(whereSeparator: { !$0.isLetter }).contains(where:{ String($0) == labels[i] }) {
                spec.index=i
                issue="Include the practice word in part \(i+1)."
                return
            }
        }
        guard let item=StudioOriginal.compile(spec.brief,spec.code), item.isValid else {
            issue=book ? "Check the title, choice labels, sentences and distinct scenes for both paths." :
                         "Check the title, sentences and game rules. At least two rounds must have different programs."
            return
        }
        done(item)
    }
}
#endif
#endif
