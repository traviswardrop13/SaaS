import SwiftUI

struct ParentProgressSummary: Decodable, Equatable {
    struct Homework: Decodable, Equatable {
        let n, goal: Int

        var label: String { "Homework today · \(n.formatted()) of \(goal.formatted()) reps" }
    }

    struct Sound: Decodable, Equatable, Identifiable {
        struct Step: Decodable, Equatable, Identifiable {
            let id: String
            let position: String
            let label: String
        }

        let id: String
        let title: String
        let count: Int
        let steps: [Step]
    }

    let thisWeek: Int  // Guided practice only
    let lastWeek: Int
    let gameWeek: Int
    var totalWeek: Int { thisWeek + gameWeek }
    var homeworkToday: Homework?
    let days: [Bool]
    let daysPracticed: Int
    let todayIndex: Int
    let sounds: [Sound]
}

struct ParentProgressView: View {
    let selectedSound: String
    let snapshot: ParentProgressSummary?
    var onSendProgress: (() async -> Bool)?

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var sending = false
    @State private var sendMessage: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Practice progress")
                    .font(.system(.largeTitle, design: .rounded).bold())
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("parent-preview-progress")
                if !selectedSound.isEmpty {
                    Label("Selected sound · \(selectedSound == "THV" ? "TH (voiced)" : selectedSound)", systemImage: "waveform")
                        .foregroundStyle(GrownUpsPalette.teal)
                }
                if let snapshot {
                    if let homework = snapshot.homeworkToday {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(homework.label).font(.headline)
                                .accessibilityIdentifier("parent-homework-today")
                            Text("Only guided practice for this assignment counts toward homework.")
                                .font(.subheadline).foregroundStyle(GrownUpsPalette.muted)
                        }
                    }
                    thisWeek(snapshot)
                    soundSteps(snapshot.sounds)
                } else {
                    Text("Practice progress will appear here.").foregroundStyle(GrownUpsPalette.muted)
                }
                if let onSendProgress {
                    Button {
                        sending = true
                        Task {
                            let sent = await onSendProgress()
                            sendMessage = sent ? "Progress sent." : "Sona couldn’t send progress. Try again."
                            sending = false
                        }
                    } label: {
                        Label(sending ? "Sending…" : "Send progress to speech therapist", systemImage: "paperplane")
                    }
                    .buttonStyle(FamilySettingsButton())
                    .disabled(sending)
                    if let sendMessage { Text(sendMessage).font(.footnote) }
                }
            }
            .familySettingsContent()
        }
        .background(GrownUpsPalette.paper.ignoresSafeArea())
        .foregroundStyle(GrownUpsPalette.ink)
        .navigationTitle("Progress")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func thisWeek(_ snapshot: ParentProgressSummary) -> some View {
        let names = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
        return VStack(alignment: .leading, spacing: 13) {
            Text("This week").font(.title3.bold()).accessibilityAddTraits(.isHeader)
            Text("\(snapshot.totalWeek.formatted()) total \(snapshot.totalWeek == 1 ? "rep" : "reps")")
                .font(.system(.title, design: .rounded).bold())
                .accessibilityIdentifier("parent-week-reps")
            Text("\(snapshot.lastWeek.formatted()) last week")
                .font(.subheadline).foregroundStyle(GrownUpsPalette.muted)
            VStack(alignment: .leading, spacing: 4) {
                Text("\(snapshot.thisWeek.formatted()) in guided practice")
                Text("\(snapshot.gameWeek.formatted()) in games and books")
            }
            .font(.subheadline)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: typeSize.isAccessibilitySize ? 3 : 7), spacing: 8) {
                ForEach(names.indices, id: \.self) { index in
                    let active = snapshot.days.indices.contains(index) && snapshot.days[index]
                    VStack(spacing: 6) {
                        Image(systemName: active ? "checkmark.circle.fill" : "circle")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(active ? GrownUpsPalette.teal : GrownUpsPalette.ink.opacity(0.35))
                        Text(String(names[index].prefix(typeSize.isAccessibilitySize ? 3 : 1)))
                            .font(.caption.weight(index == snapshot.todayIndex ? .bold : .regular))
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(names[index] + (active ? ", practiced" : ", no practice"))
                }
            }
            Text("\(snapshot.daysPracticed) \(snapshot.daysPracticed == 1 ? "day" : "days") practiced")
                .font(.footnote).foregroundStyle(GrownUpsPalette.muted)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white, in: RoundedRectangle(cornerRadius: 22))
    }

    private func soundSteps(_ sounds: [ParentProgressSummary.Sound]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Guided practice by sound").font(.title3.bold()).accessibilityAddTraits(.isHeader)
            if sounds.isEmpty {
                Text("Sound details appear after guided practice.").foregroundStyle(GrownUpsPalette.muted)
            }
            ForEach(sounds) { sound in
                VStack(alignment: .leading, spacing: 5) {
                    Text("\(sound.title) · \(sound.count.formatted()) \(sound.count == 1 ? "rep" : "reps")")
                        .font(.headline)
                    ForEach(sound.steps) { step in
                        Text(step.position.isEmpty ? step.label : "\(step.position) · \(step.label)")
                            .font(.subheadline)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(.white, in: RoundedRectangle(cornerRadius: 17))
            }
        }
    }
}
