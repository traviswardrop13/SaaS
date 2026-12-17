#if DEBUG || SONA_STUDIO
import SwiftUI
import Speech
import AVFoundation
import SonaSpeechCore

/// Only presented inside the unlocked Grown-ups area. Guided activities are
/// local. Only an adult-confirmed online original can send a brief to Sona.
@MainActor struct StudioEditorView: View {
    let childLabel: String
    let sound: String
    let focus: StudioFocus
    let allowedSounds: [String]
    let saved: [StudioActivity]
    let shared: [StudioActivity]
    let checkSound: @MainActor (String) async throws -> Bool
    let createOriginal: @MainActor (StudioOriginalBrief, String) async throws -> StudioOriginalBuild
    let save: @MainActor (StudioActivity, String?) throws -> Void
    let remove: @MainActor (String) throws -> Void

    var privateArt: @MainActor (StudioActivity, Int) -> Data? = { _,_ in nil }
    var savePrivateArt: @MainActor (Data?, StudioActivity, Int) throws -> Void = { _,_,_ in throw StudioFailure.changed }

    var premiumAccess: Bool = false
    var openPremium: (() -> Void)? = nil
    var premiumVisit: Int = 0

    private struct Turn: Identifiable {
        let id = UUID()
        let message: String
        let brief: StudioBrief
        let response: StudioCreation
    }

    @Environment(\.studioNewActivityKind) private var newActivityKind
    @Environment(\.studioStarter) private var starterIdea
    @Environment(\.studioCatalogSession) private var catalogSession
    @Environment(\.studioPassport) private var passport
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @StateObject private var purchase = StudioPurchase()
    @StateObject private var dictation = StudioDictation()
    @StateObject private var original = StudioOriginalDocument()
    @State private var fromScratch = true
    @State private var preparedShelfToken: UUID?
    @State private var history: [Turn] = []
    @State private var message = ""
    @State private var remix: StudioActivity?
    @State private var maker = StudioMaker()
    @State private var heard: StudioBrief?
    @State private var expanded = false
    @State private var issue: String?
    @State private var creating: Task<Void, Never>?
    @State private var rehearsal: StudioActivity?
    @State private var tuning: StudioActivity?
    @State private var showingArt: StudioActivity?
    @State private var onDeviceDirector = true
    @State private var privateIdea: StudioPrivateIdea?
    @State private var matchingMessage = ""
    private var concept:StudioPrivateIdea? {
        guard onDeviceDirector, message==matchingMessage, let privateIdea,
              maker.removed.isDisjoint(with:privateIdea.topics) else {return nil}
        return privateIdea
    }
    @State private var planning = false
    @State private var showSaved = false
    @State private var pendingPersonalization: StudioActivity?
    @State private var toRemove: StudioActivity?
    @FocusState private var typing: Bool

    private var choices: [String] {
        allowedSounds.filter { StudioCatalog.shared.words[$0]?.isEmpty == false }
    }
    private var target: String {
        if let current = draft ?? remix, choices.contains(current.sound) { return current.sound }
        return choices.contains(sound) ? sound : (choices.count == 1 ? choices[0] : "")
    }
    private var seed: StudioBrief {
        if let previous = history.last?.brief { return previous }
        if let remix { return StudioMaker.seed(remix, sound: target) }
        return StudioBrief(kind: "game", sound: target, interests: [], tone: "adventure",
                           length: 6, play: "world", revision: 0, design: StudioDesign())
    }
    private var plan: StudioBrief {
        let base = message.isEmpty ? seed : (heard ?? seed)
        return maker.applying(to:concept?.merging(into:base) ?? base)
    }
    private var controls: StudioMakerControls {
        StudioMakerControls(plan: plan, choices: choices, maker: $maker, expanded: $expanded) {
            typing = false
            issue = nil
        }
    }
    private func understand(_ idea: String) -> StudioBrief {
        var prior = seed
        // Clear a blank project's placeholder art so the first interest chooses
        // its own palette and ride. Revisions use the preceding recipe.
        if draft == nil && remix == nil { prior.design = nil }
        return StudioParser.parse(idea, previous: draft == nil && remix == nil ? nil : prior,
                                  catalog: .shared, defaults: prior)
    }
    private var stage: (world: String, hero: String) {
        let topic = StudioCatalog.shared.interests.first { $0.tag == plan.interests.first }
        let hero = plan.design?.hero ?? "auto"
        return (topic?.world ?? "space", hero == "auto" ? (topic?.buddy ?? "dragon") : hero)
    }
    private var editing: Bool { creating == nil && !dictation.busy && !original.busy }
    private var draft: StudioActivity? { history.last?.response.activity }
    private var availableShares: [StudioActivity] {
        guard focus.covers(FamilyHomework.localDay(Date())) else { return [] }
        return shared.filter(focus.shows)
    }
    private var canCreate: Bool { purchase.unlocked }

    // Only hand off to an unused Guided session. Switching tabs never
    // erases a parent's in-progress work or generates a second draft.
    private var guidedHandoff: (@MainActor (StudioOriginalBrief) -> Void)? {
        guard catalogSession == nil, history.isEmpty, remix == nil, message.isEmpty,
              maker == StudioMaker() || (maker.mode == "book" && maker == StudioMaker(mode:"book")) else { return nil }
        return { brief in
            guard canCreate, editing, original.current == nil, choices.contains(brief.sound),
                  focus.allowsCreation(kind:brief.kind, sound:brief.sound),
                  (try? original.proposal(defaultSound:sound,choices:choices,privateLabel:childLabel)) == brief
            else { issue = StudioFailure.changed.localizedDescription; return }
            let parsed = understand(brief.idea)
            var selection = StudioMaker()
            selection.mode = brief.kind == "book" ? "book" : parsed.kind == "game" ? parsed.play : "world"
            selection.length = brief.length
            selection.sound = brief.sound
            maker = selection
            heard = parsed
            message = brief.idea
            issue = nil
            expanded = parsed.interests.isEmpty
            fromScratch = false
        }
    }

    @ViewBuilder private func creationControls(_ reader: ScrollViewProxy) -> some View {
        if catalogSession == nil {
            if !availableShares.isEmpty && original.current == nil && original.idea.isEmpty && fromScratch {
                Button {
                    showSaved = true
                } label: {
                    Label("Start from a therapist activity", systemImage: "person.2.fill")
                        .font(.subheadline.bold()).frame(minHeight: 44)
                }
                .disabled(!editing)
                .accessibilityIdentifier("studio-shared-start")
            }
            Picker("How to create", selection:$fromScratch) {
                Text("From scratch").tag(true)
                Text("Guided").tag(false)
            }
            .pickerStyle(.segmented).disabled(!editing)
            .accessibilityIdentifier("studio-mode")
            .onChange(of:fromScratch) { _ in
                typing = false
                issue = nil
                reader.scrollTo("studio-mode",anchor:.top)
            }.id("studio-mode")
        }
        if fromScratch {
            StudioOriginalEditor(project:original, purchase:purchase, dictation:dictation,
                choices:choices, defaultSound:sound, privateLabel:childLabel, focus:focus, saved:saved,
                checkSound:checkSound, create:createOriginal, save:saveOriginal,
                moveTo:{ anchor in reader.scrollTo(anchor,anchor:.top) },
                useGuided: guidedHandoff)
                .onAppear { startCatalogDraft() }
                .onChange(of: original.tokenForReset) { _ in
                    prepareShelfDraft()
                    startCatalogDraft()
                }
        } else {
            conversation
        }
    }

    private var editorContent: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if showSaved {
                        savedList
                    } else if choices.isEmpty {
                        Text("This practice plan doesn’t have a supported Studio sound yet. You can still open saved activities.")
                        StudioPassportControls(suggest:nil)
                    } else if !canCreate {
                        offer
                        if catalogSession == nil { StudioPassportControls(suggest:nil) }
                    } else {
                        creationControls(reader)
                    }
                    if let issue {
                        Label(issue, systemImage: "exclamationmark.circle")
                            .font(.callout).foregroundStyle(Ink.error)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("studio-issue")
                    }
                    if !fromScratch && !showSaved && canCreate && !choices.isEmpty { composer }
                }
                .padding(16)
                .frame(maxWidth: 560, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .onChange(of: fromScratch) { direct in
                if !direct && !message.isEmpty { reader.scrollTo("composer", anchor: .bottom) }
            }
            .onChange(of: history.last?.id) { _ in reader.scrollTo("reply", anchor: .top) }
            .onChange(of: showSaved) { value in
                if value { reader.scrollTo("studio-library", anchor: .top) }
                else { reader.scrollTo(fromScratch ? "studio-mode" : "reply", anchor: .top) }
            }
            .onChange(of: message) { text in
                if text != matchingMessage { privateIdea=nil; matchingMessage="" }
            }
            .task(id: message) {
                guard !message.isEmpty else { heard = nil; return }
                try? await Task.sleep(nanoseconds: 160_000_000)
                guard !Task.isCancelled else { return }
                heard = understand(message)
            }
            .onChange(of: typing) { focused in
                if focused { reader.scrollTo("composer", anchor: .bottom) }
            }
        }
        .background(Ink.paper.ignoresSafeArea())
        .foregroundStyle(Ink.ink)
        .tint(Ink.teal)
        .navigationTitle(showSaved ? "Saved activities" : "Sona Studio")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                if catalogSession == nil {
                    Button(showSaved ? "Studio" : (availableShares.isEmpty ? "Saved (\(saved.count))" : "Library")) {
                        typing = false
                        showSaved.toggle()
                        issue = nil
                    }
                    .disabled(!editing)
                    .accessibilityIdentifier("studio-saved")
                }
            }
        }
    }

    private var editorSheets: some View {
        editorContent
        .sheet(isPresented:$planning) {
            StudioPlanPreview(original:plan,useAI:onDeviceDirector) { next in
                maker.mode="world"
                maker.suggested=next.interests
                maker.engines=next.engines
                maker.hero=next.design?.hero
                maker.vehicle=next.design?.vehicle
                maker.palette=next.design?.palette
                maker.mission=next.design?.mission
                expanded=true
                issue=nil
            }
        }
        .sheet(item:$tuning) { item in
            StudioTuner(activity:item,accept:{ edited in
                defer { tuning = nil }
                guard editing, canCreate, let prior=history.last, prior.response.activity.id==item.id,
                      focus.allowsCreation(prior.brief), edited.isValid else { return }
                var recipe=prior.brief
                recipe.engines=edited.levels?.map(\.engine)
                if item.levels != edited.levels { recipe.rules=nil }
                let creation=StudioCreation(activity:edited,source:"edited")
                history=Array(history.suffix(4))+[Turn(message:"Keep my edits and review a new copy.",brief:recipe,response:creation)]
                expanded=false
                issue=nil
            },cancel:{tuning=nil}).id(item.id)
        }
        .sheet(item:$rehearsal) { item in
            StudioRehearsal(activity:item) { rehearsal = nil }
                .id(item.id)
        }
        .sheet(item:$showingArt) { item in
            StudioPrivateArt(activity:item,canCreate:canCreate,load:privateArt,save:savePrivateArt)
        }
    }

    var body: some View {
        editorSheets
        .confirmationDialog("Replace your current draft?", isPresented: Binding(
            get: { pendingPersonalization != nil },
            set: { if !$0 { pendingPersonalization = nil } }
        ), titleVisibility: .visible, presenting: pendingPersonalization) { item in
            Button("Replace draft", role: .destructive) { personalize(item) }
            Button("Keep editing", role: .cancel) { showSaved = false }
        } message: { _ in
            Text("You’ll lose unsaved changes to this draft. Saved and shared activities will stay the same.")
        }
        .onChange(of: shared) { items in
            if let pendingPersonalization, !items.contains(pendingPersonalization) {
                self.pendingPersonalization = nil
            }
        }
        .alert("Remove this activity?", isPresented: Binding(
            get: { toRemove != nil }, set: { if !$0 { toRemove = nil } }
        ), presenting: toRemove) { item in
            Button("Keep", role: .cancel) {}
            Button("Remove", role: .destructive) {
                do {
                    try remove(item.id)
                    if (original.versions + original.future).contains(where: { $0.id == item.id }) { original.clear() }
                    if remix?.id == item.id || history.contains(where: { $0.response.activity.id == item.id }) {
                        reset()
                    }
                    issue = nil
                } catch { issue = error.localizedDescription }
            }
        } message: { item in
            Text("“\(item.title)” will be removed from this child’s shelf on this device.")
        }
        .task(id: premiumVisit) {
            prepareShelfDraft()
            purchase.updatePremiumAccess(premiumAccess)
            await purchase.refresh()
        }
        .onChange(of: premiumAccess) { granted in
            purchase.updatePremiumAccess(granted)
        }
        .onChange(of: scenePhase) { phase in
            if phase != .active { dictation.cancel() }
            if phase == .background { original.clear() }
            #if SONA_STUDIO_SALES
            if phase == .active { Task { await purchase.refresh() } }
            #endif
        }
        .onChange(of: allowedSounds) { _ in reset() }
        .onChange(of: focus) { _ in reset() }
        .onChange(of: purchase.unlocked) { active in
            if !active { reset() }
        }
        .onDisappear { reset() }
        .nativeReminderAudioOwner(dictation) { await $0.close() }
        .preferredColorScheme(.light)
    }

    @ViewBuilder private var conversation: some View {
        if let turn = history.last {
            HStack {
                if history.count > 1 {
                    Button {
                        history.removeLast()
                        maker = StudioMaker()
                        expanded = false
                        heard = nil
                        message = ""
                        issue = nil
                    } label: { Label("Undo", systemImage: "arrow.uturn.backward") }
                }
                Spacer()
                Button("Start over", action: reset)
            }
            .frame(minHeight: 44)
            .disabled(!editing)
            .id("reply")
            Text(verbatim: turn.message)
                .padding(14)
                .background(Ink.teal, in: RoundedRectangle(cornerRadius: 18))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.leading, 26)
                .privacySensitive()
            review(turn.response)
        } else if let remix {
            StudioCover(world: remix.world, buddy: remix.buddy, title: remix.title, caption: "Remixing for \(childLabel)")
                .privacySensitive().id("reply")
            Text("Try a new setting or change the game. The original stays on the shelf.")
                .fixedSize(horizontal: false, vertical: true)
            Button("Start over", action: reset).disabled(!editing)
        } else {
            StudioCover(world: stage.world, buddy: stage.hero,
                        title: plan.interests.isEmpty ? "What does your child love?" : StudioMaker.name(plan.kind == "book" ? "book" : plan.play),
                        caption: "Creating for \(childLabel)")
                .privacySensitive()
                .id("reply")
            Text("Tell me a few favorites. We can build a world, make a coloring book or tell a story.")
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let current = draft ?? remix {
                shortcuts([current.steps.count == 6 ? "Make it shorter" : "Make it longer",
                           current.kind == "game" && current.play == "world" ? "Make it a coloring book" : "Make it a world",
                           current.kind == "book" ? "Tell me another story" : "Collect shells", "Make it silly"])
            } else {
                StudioPassportControls(suggest: { message = $0 })
                shortcuts(["A fossil dig, then bowling with dinosaurs", "A silly space book", "Ocean coloring book"])
            }
            controls.disabled(!editing)
            if !focus.allowsCreation(plan) {
                VStack(alignment:.leading,spacing:8) {
                    Text("This practice plan needs different words. A game can use the words from the plan and keep your theme.")
                        .fixedSize(horizontal:false,vertical:true)
                    Button("Make a game instead") {
                        maker.mode = "world"
                        issue = nil
                    }.frame(minHeight:44).font(.headline)
                }.padding(12).background(Ink.mint,in:RoundedRectangle(cornerRadius:16))
            } else if !focus.sound.isEmpty && plan.sound != focus.sound && !plan.sound.isEmpty {
                Text("This will appear on the shelf when the practice sound is " + plan.sound + ".")
                    .font(.callout).foregroundStyle(Ink.muted)
            }
            VStack(spacing: 4) {
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $message)
                        .focused($typing)
                        .disabled(!editing)
                        .frame(height: typeSize.isAccessibilitySize ? 150 : 74)
                        .accessibilityLabel(draft == nil ? "Your idea" : "What would you change?")
                        .accessibilityIdentifier("studio-message")
                        .privacySensitive()
                    if message.isEmpty {
                        Text(draft == nil ? "They love robots and rockets…" : "What would you like to change?")
                            .foregroundStyle(Ink.muted).padding(.horizontal, 5).padding(.top, 8)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                HStack(spacing: 8) {
                    if dictation.available || dictation.busy {
                        Button {
                            typing = false
                            if dictation.busy { dictation.finish() }
                            else {
                                issue = nil
                                dictation.start { words in
                                    if words.isEmpty { issue = "I didn’t catch that. Try again or type your idea." }
                                    else { message += (message.isEmpty ? "" : " ") + words }
                                }
                            }
                        } label: {
                            Image(systemName: dictation.busy ? "stop.fill" : "mic.fill")
                                .font(.title3)
                                .frame(width: 44, height: 44)
                                .foregroundStyle(dictation.busy ? Ink.error : Ink.teal)
                                .background(Ink.mint, in: Circle())
                        }
                        .disabled(creating != nil)
                        .accessibilityLabel(dictation.busy ? "Stop listening" : "Dictate an idea on this device")
                        .accessibilityIdentifier("studio-dictate")
                    }
                    if dictation.busy {
                        Text("Listening on this device…").font(.footnote.weight(.medium))
                    }
                    if !dictation.busy {
                        Menu {
                            ForEach(StudioCatalog.shared.interests.sorted { $0.tag < $1.tag }, id: \.tag) { topic in
                                Button(topic.item + "  " + topic.tag.capitalized) {
                                    maker.removed.remove(topic.tag)
                                    message += (message.isEmpty ? "" : " ") + topic.tag
                                    issue = nil
                                }
                            }
                        } label: {
                            Image(systemName: "plus.circle").font(.title2)
                                .frame(width: 44, height: 44)
                        }
                        .disabled(creating != nil)
                        .accessibilityLabel("Choose an interest")
                        .accessibilityIdentifier("studio-interests")
                    }
                    Spacer(minLength: 0)
                    if !dictation.busy {
                        Button {
                            submit()
                        } label: {
                            if creating != nil { ProgressView().tint(.white).accessibilityLabel("Preparing a draft") }
                            else if typeSize.isAccessibilitySize {
                                Image(systemName: "arrow.up").accessibilityLabel(draft == nil ? "Create" : "Revise")
                            } else { Label(draft == nil ? "Create" : "Revise", systemImage: "arrow.up") }
                        }
                        .buttonStyle(StudioAction())
                        .disabled(!editing || (message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && (draft ?? remix) == nil))
                        .accessibilityIdentifier("studio-send")
                    }
                }
            }
            .padding(12)
            .background(.white, in: RoundedRectangle(cornerRadius: 22))
            .overlay { RoundedRectangle(cornerRadius: 22).stroke(typing ? Ink.teal : Ink.line, lineWidth: typing ? 2 : 1) }
            .id("composer")
            if creating != nil {
                Button("Cancel") {
                    creating?.cancel()
                    creating=nil
                }.frame(minHeight:44)
            }
            if onDeviceDirector && StudioDirector.available && !message.isEmpty {
                if let concept {
                    VStack(alignment:.leading,spacing:7) {
                        Label("Your story idea",systemImage:"sparkles").font(.headline)
                        Text(verbatim:concept.premise).fixedSize(horizontal:false,vertical:true)
                        Text("Check this idea before creating. Your message stays on this device.")
                            .font(.footnote)
                        Button("Remove idea") { privateIdea=nil; matchingMessage="" }.frame(minHeight:44)
                    }.padding(14).background(Ink.mint,in:RoundedRectangle(cornerRadius:18)).disabled(!editing)
                } else {
                    Button(action:matchIdea) {
                        Label("Find a theme for my idea",systemImage:"sparkles").font(.headline).frame(minHeight:44)
                    }.disabled(!editing).accessibilityIdentifier("studio-find-theme")
                    Text("For details Sona missed, try on-device AI. Leave out names and personal information.")
                        .font(.footnote).fixedSize(horizontal:false,vertical:true)
                }
            }
            if plan.play == "world", !plan.interests.isEmpty, choices.contains(plan.sound) {
                Button {
                    typing=false
                    if !message.isEmpty { heard=understand(message) }
                    planning=true
                } label: {
                    Label("Suggest a game plan",systemImage:"sparkles").font(.headline)
                        .frame(maxWidth:.infinity,minHeight:44)
                }.disabled(!editing).accessibilityIdentifier("studio-suggest")
            }
            controls.settings.disabled(!editing)
            if expanded {
                Button(draft == nil ? "Create" : "Revise", action: submit)
                    .buttonStyle(StudioAction(fullWidth: true))
                    .disabled(!editing)
                    .accessibilityIdentifier("studio-customize-apply")
            }

            if StudioDirector.available {
                Toggle("Write with on-device AI", isOn: $onDeviceDirector)
                    .disabled(!editing).font(.headline)
            }
            Label(StudioDirector.available && onDeviceDirector ?
                "If on-device AI can’t finish a checked draft, Sona uses a guided one." :
                "Guided creation uses the themes and settings you choose on this device.", systemImage: "lock.fill")
                .font(.footnote).foregroundStyle(Ink.muted)
        }
    }

    private func shortcuts(_ examples: [String]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(examples, id: \.self) { example in
                    Button {
                        if example == "Make it a coloring book" || example == "Make it a world" { maker.mode = nil }
                        if example == "Make it shorter" || example == "Make it longer" { maker.length = nil }
                        if example == "Make it silly" { maker.tone = nil }
                        if example == "Add dinosaurs" { maker.removed.remove("dinosaurs") }
                        message = example
                        issue = nil
                    } label: {
                        Text(example).font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14).frame(minHeight: 44)
                            .background(Ink.mint, in: Capsule())
                    }
                    .accessibilityHint("Puts this idea in the message box.")
                }
            }
        }
        .disabled(!editing)
    }

    @ViewBuilder private func review(_ creation: StudioCreation) -> some View {
        let activity = creation.activity
        let book = activity.kind == "book"
        let isSaved = saved.contains { $0.id == activity.id }
        StudioCover(world: activity.world, buddy: activity.buddy, title: activity.title,
                    caption: "\(activity.sound) sound  ·  \(activity.steps.count) \(book ? "pages" : "turns")")
        VStack(alignment: .leading, spacing: 7) {
            Label(creation.source == "edited" ? "Edited copy" : creation.source == "ai" ? "AI draft" : creation.source == "device" ? "On-device AI draft" : "Guided draft", systemImage: "sparkles")
                .font(.subheadline.bold()).foregroundStyle(Ink.teal)
            Text(activity.interests.map { $0.capitalized }.joined(separator: " · "))
                .font(.system(.headline, design: .rounded))
            if !book {
                if let design = activity.design {
                    StudioMakerSummary(activity: activity, design: design)
                } else { Text(playDescription(activity.play)).font(.subheadline) }
            }
            Text("Review each \(book ? "page" : "turn") before adding it to your child’s shelf.")
                .font(.subheadline).foregroundStyle(Ink.muted)
        }
        Button {
            typing = false
            rehearsal = activity
        } label: {
            Label(book ? "Read both endings" : "Try the games", systemImage:book ? "book.fill" : "gamecontroller.fill")
                .font(.system(.headline,design:.rounded))
                .frame(maxWidth:.infinity,minHeight:50)
                .background(Ink.mint,in:RoundedRectangle(cornerRadius:16))
        }
        .buttonStyle(.plain).disabled(!editing)
        .accessibilityHint("Opens a private preview without practice credit.")
        .accessibilityIdentifier("studio-try-draft")
        if activity.steps.allSatisfy({ $0.scene != nil }) {
            Button { typing=false; tuning=activity } label: {
                Label(book ? "Edit individual pages" : "Edit individual stops",systemImage:"slider.horizontal.3")
                    .font(.headline).frame(maxWidth:.infinity,minHeight:44)
            }.disabled(!editing || !message.isEmpty)
                .accessibilityIdentifier("studio-edit-stops")
        }
        VStack(spacing: 0) {
            ForEach(activity.steps.indices, id: \.self) { index in
                if index != 0 { Divider().padding(.horizontal, 14) }
                if index == 2, let fork = activity.fork {
                    pathTitle(fork.left)
                }
                stepRow(activity, index: index, book: book)
            }
            if let fork = activity.fork {
                pathTitle(fork.right)
                ForEach(2..<activity.steps.count, id:\.self) { i in
                    stepRow(activity.reading(alternate:true), index:i, book:true)
                }
            }
        }
        .background(.white, in: RoundedRectangle(cornerRadius: 20))
        StudioIllustrationPrint(activity:activity)
        if isSaved {
            if book { artButton(activity) }
            Label(focus.shows(activity) ? "Saved to \(book ? "Books" : "Games") for the \(activity.sound) sound on this device." :
                "Saved on this device. Switch to the \(activity.sound) sound to see it on the shelf.",
                  systemImage: "checkmark.circle.fill")
                .font(.headline).foregroundStyle(Ink.teal)
        } else {
            Button {
                guard canCreate else { issue = StudioFailure.subscription.localizedDescription; return }
                guard focus.allowsCreation(history.last?.brief ?? plan) else {
                    issue = "The practice plan changed. Start a new activity."
                    return
                }
                do { try save(activity, nil); issue = nil }
                catch { issue = error.localizedDescription }
            } label: {
                Label("Add to \(book ? "Books" : "Games")", systemImage: "plus")
            }
            .buttonStyle(StudioAction(fullWidth: true))
            .disabled(!editing || !choices.contains(activity.sound))
            .accessibilityIdentifier("studio-save")
        }
    }

    @ViewBuilder private func artButton(_ activity:StudioActivity) -> some View {
        if #available(iOS 18.4,*) {
            Button { showingArt = activity } label: {
                Label("Book illustrations",systemImage:"photo.on.rectangle.angled")
                    .font(.subheadline.bold()).frame(minHeight:44)
            }.disabled(!editing)
        }
    }

    private func pathTitle(_ title:String) -> some View {
        Label(title,systemImage:"arrow.triangle.branch").font(.headline)
            .padding(12).frame(maxWidth:.infinity,alignment:.leading).background(Ink.mint)
    }

    private func stepRow(_ activity: StudioActivity, index: Int, book: Bool) -> some View {
        let step = activity.steps[index]
        return HStack(alignment: .top, spacing: 12) {
            if !typeSize.isAccessibilitySize {
                if let design = activity.design, ["color","race","build","trail"].contains(activity.route[index]) {
                    StudioMakerPicture(activity: activity, design: design, index: index)
                        .frame(width: 90, height: 78)
                } else {
                    StudioPlayScene(activity: activity, index: index)
                        .frame(width: 90, height: 78)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                let label = book ? "Page" : (activity.design == nil ? "Turn" : activity.station(index).name)
                Text("\(index + 1) · \(label)").font(.caption.bold()).foregroundStyle(Ink.muted)
                Text(verbatim: step.text).fixedSize(horizontal: false, vertical: true)
                HStack {
                    StudioIllustrationWord(word:step.word).frame(width:32,height:32).accessibilityHidden(true)
                    Text(step.word).font(.subheadline.bold()).foregroundStyle(Ink.teal)
                    if let level = activity.levels?[index] {
                        Spacer()
                        Label(level.reward.capitalized,systemImage:"star.fill").font(.caption.bold()).foregroundStyle(Ink.muted)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(15)
        .accessibilityElement(children: .combine)
    }

    private func playDescription(_ play: String) -> String {
        switch play {
        case "sequence": return "Watch the pattern, then repeat it."
        case "match": return "Look for matching pairs."
        default: return "Find the picture in each group."
        }
    }

    private func saveOriginal(_ activity: StudioActivity) throws {
        guard canCreate else { throw StudioFailure.subscription }
        if let catalogSession {
            guard catalogSession.isCurrent(), activity.isOriginal, activity.kind == catalogSession.start.kind,
                  activity.sound == catalogSession.start.focus.sound else { throw StudioFailure.changed }
        }
        let plan = original.current == activity ? original.versions.last?.offlinePlan : nil
        try save(activity, checkedPlan(plan, for: activity))
    }

    private func checkedPlan(_ candidate: String?, for item: StudioActivity) -> String? {
        #if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
        guard candidate != nil, focus.allowsCreation(kind:item.kind, sound:item.sound) else { return nil }
        let access = StudioImagineAccess(sounds:choices, books:choices, profileLabel:childLabel)
        return access.checkedPlan(candidate, for:item)
        #else
        return nil
        #endif
    }

    private func reopen(_ item: StudioActivity) {
        let candidate = passport.flatMap { $0.library.offlinePlan(for:item, owner:$0.owner) }
        original.open(item, offlinePlan:checkedPlan(candidate, for:item))
    }

    private func prepareShelfDraft() {
        guard preparedShelfToken != original.tokenForReset, catalogSession == nil,
              original.current == nil, original.idea.isEmpty, draft == nil, remix == nil,
              let kind = newActivityKind, kind == "book" || kind == "game" else { return }
        original.kind = kind
        // Only prefill the first visit. Reset and restore must respect a parent's edits.
        if preparedShelfToken == nil, let starterIdea { original.idea = starterIdea }
        if kind == "book" { maker.mode = "book" }
        preparedShelfToken = original.tokenForReset
    }

    private func startCatalogDraft() {
        guard let session = catalogSession, let owner = passport?.library.context?.owner,
              session.isCurrent(), choices.contains(session.start.focus.sound) else { return }
        _ = session.start.begin(original, owner: owner, focus: focus,
                                today: FamilyHomework.localDay(Date()), canCreate: canCreate)
    }

    private func personalize(_ item: StudioActivity) {
        pendingPersonalization = nil
        guard editing, original.personalize(item, shared: shared, focus: focus, choices: choices,
                                           today: FamilyHomework.localDay(Date()), canCreate: canCreate) else {
            issue = "This activity is no longer available to personalize. Check Sona Premium and the current practice sound."
            return
        }
        issue = nil
        fromScratch = true
        showSaved = false
    }

    @ViewBuilder private var therapistList: some View {
        let items = availableShares
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("From your therapist").font(.system(.title3, design: .rounded).bold())
                Text(canCreate
                     ? "Make a new version with the same sound and a similar structure. Add your child’s interests before you create it. The original stays in Games or Books."
                     : "Play these free in Games or Books. Sona Premium lets you make your own versions.")
                    .font(.callout).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        Label(item.kind == "book" ? "Book · \(item.sound) sound" : "Game · \(item.sound) sound",
                              systemImage: item.kind == "book" ? "book.fill" : "gamecontroller.fill")
                            .font(.subheadline.bold()).foregroundStyle(Ink.teal)
                        Text(verbatim: item.title).font(.headline).privacySensitive()
                        if canCreate && choices.contains(item.sound) &&
                            focus.allowsCreation(kind: item.kind, sound: item.sound) {
                            Button {
                                if original.current != nil || !original.idea.isEmpty {
                                    pendingPersonalization = item
                                } else { personalize(item) }
                            } label: {
                                Label("Make my own version", systemImage: "wand.and.stars")
                                    .font(.subheadline.bold()).frame(minHeight: 44)
                            }
                            .accessibilityHint("Start a new idea. No text or artwork from the shared activity is sent.")
                            .accessibilityIdentifier("studio-personalize-shared")
                            .disabled(!editing)
                        } else if canCreate {
                            Text("This practice plan only allows playback for this activity.")
                                .font(.footnote).foregroundStyle(Ink.muted)
                        }
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Ink.mint, in: RoundedRectangle(cornerRadius: 18))
                }
            }
        }
    }

    @ViewBuilder private var savedList: some View {
        Text("Made for \(childLabel)").font(.system(.title2, design: .rounded).bold()).privacySensitive()
            .id("studio-library")
        therapistList
        if !availableShares.isEmpty {
            Text("Saved on this device").font(.system(.title3, design: .rounded).bold())
        }
        Text("Open Games or Books when the matching sound is active. A therapist’s practice plan takes priority.")
            .foregroundStyle(Ink.muted)
        if saved.isEmpty {
            Button("Create an activity") { showSaved = false }
                .buttonStyle(StudioAction(fullWidth: true))
        }
        ForEach(saved) { activity in
            HStack(spacing: 10) {
                if !typeSize.isAccessibilitySize {
                    Group {
                        if let source = activity.steps.first?.script {
                            StudioScriptPoster(source:source,book:activity.kind == "book")
                        } else { StudioPlayScene(activity: activity, index: 0, cover: true) }
                    }
                        .frame(width: 76, height: 76)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: activity.title).font(.headline)
                    let category = activity.kind == "book" ? "Book" : (activity.isOriginal ? "Original game" : StudioMaker.name(activity.play))
                    Text("\(category) · \(activity.sound) sound")
                        .font(.subheadline)
                    if activity.isOriginal {
                        Button("Preview") { rehearsal = activity }
                            .font(.subheadline.bold()).frame(minHeight:44)
                    } else {
                        StudioIllustrationPrint(activity:activity)
                        if activity.kind == "book" { artButton(activity) }
                    }
                    if canCreate && !choices.isEmpty {
                        Button {
                            reset()
                            fromScratch = activity.isOriginal
                            if fromScratch {
                                reopen(activity)
                            } else {
                                remix = activity
                                expanded = true
                            }
                            showSaved = false
                        } label: {
                            Label(activity.isOriginal ? "Revise a copy" : "Remix", systemImage: "wand.and.stars").font(.subheadline.bold())
                                .foregroundStyle(Ink.teal).frame(minHeight: 44)
                        }
                        .accessibilityHint("Start a new draft without changing this activity.")
                        .accessibilityIdentifier("studio-remix")
                    }
                }
                Spacer()
                Button(role: .destructive) { toRemove = activity } label: {
                    Image(systemName: "trash").frame(width: 44, height: 44)
                }.accessibilityLabel("Remove \(activity.title)")
            }
            .padding(12).background(.white, in: RoundedRectangle(cornerRadius: 18))
        }
    }

    @ViewBuilder private var offer: some View {
        if let start = catalogSession?.start {
            Text("Customize \(start.title)").font(.title2.bold())
            Text("Start with an editable idea, add a theme and review your new version. The original stays on the shelf.")
        } else {
            StudioCover(world: "forest", buddy: "fox", title: "Make a game or book from scratch", caption: "Sona Studio")
            Text("Describe what your child loves and choose a practice sound. Try the game or read both story endings, then ask for changes before saving.")
        }
        Text("Create and revise games and books with Sona Premium.")
            .font(.subheadline.weight(.semibold))
        Label("Play saved and therapist-shared activities free in Games and Books.", systemImage: "gift.fill")
            .foregroundStyle(Ink.teal)
        if purchase.busy {
            ProgressView("Checking Sona Premium…")
        } else if let openPremium {
            Button("View Premium plans or restore", action: openPremium)
                .buttonStyle(StudioAction(fullWidth: true))
                .accessibilityHint("See plans or restore an existing purchase.")
                .accessibilityIdentifier("studio-premium")
        } else {
            Button("Check Premium access") { Task { await purchase.refresh() } }.frame(minHeight: 44)
        }
    }

    private func matchIdea() {
        guard editing, canCreate, StudioDirector.available else {return}
        let original=message
        guard StudioPrivateIdea.input(original) != nil else {
            issue="Try a short idea with only interests. Leave out personal details, numbers and links."
            return
        }
        issue=nil
        typing=false
        creating=Task { @MainActor in
            defer { if !Task.isCancelled { creating=nil } }
            let note=await StudioPrivateIdea.match(original)
            guard !Task.isCancelled, message==original, canCreate else {return}
            guard let note, maker.removed.isDisjoint(with:note.topics) else {
                issue="I couldn’t match this safely. Tap + to pick a favorite or try a different idea."
                return
            }
            matchingMessage=original
            privateIdea=note
        }
    }

    private func reset() {
        original.clear()
        pendingPersonalization = nil
        privateIdea=nil
        matchingMessage=""
        creating?.cancel()
        creating = nil
        dictation.cancel()
        typing = false
        message = ""
        issue = nil
        history = []
        maker = StudioMaker()
        remix = nil
        heard = nil
        expanded = false
        toRemove = nil
        rehearsal = nil
        tuning = nil
        showingArt = nil
        planning = false
        prepareShelfDraft()
    }

    private func submit() {
        let idea = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard editing, canCreate, !choices.isEmpty else { return }
        guard idea.count <= 500 else { issue = "Try a shorter idea, up to 500 characters."; return }
        // Parse again now. A tap immediately after dictation must not send a stale preview.
        let base=understand(idea)
        let note=concept
        let brief=maker.applying(to:note?.merging(into:base) ?? base)
        guard !brief.interests.isEmpty else {
            issue = "Tell me one favorite thing, like dinosaurs, trains or the ocean. Tap + for more ideas."
            return
        }
        guard choices.contains(brief.sound) else {
            issue = "Choose a sound from the current practice plan, then try again."
            return
        }
        guard focus.allowsCreation(brief) else {
            issue = "This book wouldn’t fit the current plan. Choose a game to use the assigned practice words."
            return
        }
        guard brief.hasValidDesign else { issue = "Check the selected game order and try again."; return }
        guard saved.count < 16 else { issue = StudioFailure.full.localizedDescription; return }
        let summary = StudioMaker.name(brief.kind == "book" ? "book" : brief.play)
        let request = idea.isEmpty ? "Try these settings for \(summary.lowercased()) mode." : idea
        typing = false
        issue = nil
        creating = Task { @MainActor in
            defer { if !Task.isCancelled { creating = nil } }
            do {
                try Task.checkCancellation()
                // Use the same local selector as playback before spending a
                // generation on a game which would be unavailable here.
                if brief.kind == "game" {
                    let available = try await checkSound(brief.sound)
                    try Task.checkCancellation()
                    guard available else {
                        issue = "This profile can’t play a game with that sound yet. Try a different sound or make a story to read together."
                        return
                    }
                }
                let creation: StudioCreation
                guard canCreate else { throw StudioFailure.subscription }
                if onDeviceDirector, let directed = await StudioDirector.direct(brief,idea:note) {
                    creation = StudioCreation(activity:directed,source:"device")
                } else {
                    try Task.checkCancellation()
                    if note != nil { issue="I made a guided draft with the matched themes. The extra story idea couldn’t be used." }
                    creation = StudioCreation(activity:StudioSamples.make(brief),source:"guided")
                }
                guard canCreate else { throw StudioFailure.subscription }
                guard !Task.isCancelled, creation.activity.isValid, choices.contains(creation.activity.sound),
                      creation.activity.sound == brief.sound, creation.activity.kind == brief.kind,
                      creation.activity.play == brief.play, creation.activity.design == brief.design,
                      brief.matchesRoute(creation.activity), creation.activity.steps.count == brief.length else {
                    if !Task.isCancelled { issue = "The draft didn’t match your idea. Please try again." }
                    return
                }
                history = Array(history.suffix(4)) + [Turn(message: request, brief: brief, response: creation)]
                maker = StudioMaker()
                expanded = false
                heard = nil
                message = ""
            } catch {
                guard !Task.isCancelled else { return }
                issue = error.localizedDescription
                if case StudioFailure.subscription = error { await purchase.refresh() }
            }
        }
    }
}

private typealias Ink = StudioEditorInk

enum StudioEditorInk {
    static let paper = Color(red: 1, green: 0.961, blue: 0.914)
    static let mint = Color(red: 0.86, green: 0.95, blue: 0.93)
    static let teal = Color(red: 0.04, green: 0.42, blue: 0.44)
    static let ink = Color(red: 0.153, green: 0.137, blue: 0.216)
    static let muted = Color(red: 0.40, green: 0.36, blue: 0.46)
    static let line = Color(red: 0.88, green: 0.85, blue: 0.81)
    static let error = Color(red: 0.65, green: 0.20, blue: 0.18)
}

private struct StudioCover: View {
    let world: String
    let buddy: String
    let title: String
    let caption: String
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 8) {
                Text(caption).font(.subheadline.weight(.semibold))
                Text(verbatim: title).font(.system(.title2, design: .rounded).weight(.heavy))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !typeSize.isAccessibilitySize {
                NativeSetupArtworkImage(path: "/assets/crafted/buddy-\(buddy)-cheer.webp")
                    .frame(width: 108, height: 108).shadow(color: Ink.ink.opacity(0.3), radius: 7, y: 7)
                    .accessibilityHidden(true)
            }
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(minHeight: 144)
        .background {
            Image("customize-" + world).resizable().scaledToFill()
                .overlay(LinearGradient(colors: [Ink.ink.opacity(0.95), Ink.ink.opacity(0.79), Ink.ink.opacity(typeSize.isAccessibilitySize ? 0.75 : 0.10)],
                                        startPoint: .leading, endPoint: .trailing))
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

struct StudioAction: ButtonStyle {
    var fullWidth = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(.headline, design: .rounded).bold())
            .padding(.horizontal, 16).padding(.vertical, 10)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: fullWidth ? 52 : 44)
            .modifier(EchoAction())
            .opacity(configuration.isPressed ? 0.78 : 1)
    }
}

/// Reuse Sona's strictly on-device driver. No request for new permissions, no
/// server fallback, and no practice events. The adult edits before sending.
@MainActor final class StudioDictation: ObservableObject {
    @Published private(set) var busy = false
    private var listening: Task<Void, Never>?
    private var discard = false
    private static let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))

    var available: Bool { Self.canDictate }

    static var canDictate: Bool {
        AVAudioSession.sharedInstance().recordPermission == .granted &&
        SFSpeechRecognizer.authorizationStatus() == .authorized &&
        recognizer?.supportsOnDeviceRecognition == true
    }

    func start(_ receive: @escaping @MainActor (String) -> Void) {
        guard !busy, available else { return }
        busy = true
        discard = false
        listening = Task { @MainActor [self] in
            let driver = ApplePracticeAudioDriver()
            var started = false
            do {
                try Task.checkCancellation()
                try await driver.openMicrophone(onFrame: { _ in }, onInterruption: { [weak self] in self?.cancel() })
                started = await driver.startRecognition(words: [], maxMilliseconds: 15_000)
                if started { try? await Task.sleep(nanoseconds: 15_000_000_000) }
            } catch { started = false }
            let text = await driver.closeMicrophone().trimmingCharacters(in: .whitespacesAndNewlines)
            if !discard { receive(started ? text : "") }
            busy = false
            listening = nil
        }
    }

    func finish() { listening?.cancel() }
    func cancel() { discard = true; finish() }
    func close() async { cancel(); await listening?.value }
}
#endif
