import SwiftUI

/// Only local profiles in this same household can take part. The family
/// board receives an alias and one daily total, never the profile's name.
struct DailyArcadeContext {
    let owner: String
    let household: [String]
    let dates: Set<String>
    let games: [NativeGame]
    var ledger: ArcadeLedger { ArcadeLedger(owner: owner) }

    func standings(day: String) -> [ArcadeStanding] {
        guard ledger.joinsFamilyBoard else { return [] }
        return ArcadeStanding.ranked(household.enumerated().compactMap { index, key in
            let player = ArcadeLedger(owner: key)
            guard player.joinsFamilyBoard else { return nil }
            return (key == owner ? "You" : "Player \(index + 1)", player.board(day).total)
        })
    }
}

private struct DailyArcadeKey: EnvironmentKey {
    static let defaultValue: DailyArcadeContext? = nil
}
extension EnvironmentValues {
    var dailyArcade: DailyArcadeContext? {
        get { self[DailyArcadeKey.self] }
        set { self[DailyArcadeKey.self] = newValue }
    }
}

struct DailyAttemptsLabel: View {
    let game: NativeGame
    @Environment(\.dailyArcade) private var daily
    var body: some View {
        if let daily {
            TimelineView(.everyMinute) { tick in
                let day = daily.ledger.board(ArcadeCalendar.day(tick.date))
                let left = day.left(game.shippingID)
                HStack(spacing: 5) {
                    ForEach(0..<2, id: \.self) { i in
                        Image(systemName: left > i ? "star.fill" : "star")
                            .foregroundStyle(left > i ? Color.orange : Color.secondary)
                    }.accessibilityHidden(true)
                    Text(left == 0 ? "Practice" : left == 1 ? "1 try left" : "2 tries left")
                }
                .font(.system(.caption, design: .rounded).bold())
                .accessibilityLabel(left == 0 ? "Practice only until tomorrow" : "\(left) ranked tries remaining today")
            }
        }
    }
}

struct DailyArcadeTile: View {
    var streakOnly = false
    @Environment(\.dailyArcade) private var daily
    @State private var details = false
    var body: some View {
        if let daily {
            TimelineView(.everyMinute) { tick in
                let day = ArcadeCalendar.day(tick.date)
                let streak = ArcadeCalendar.streak(daily.dates, on: day)
                Button { details = true } label: {
                    if streakOnly {
                        HStack(spacing: 5) {
                            Image(systemName: "flame.fill").foregroundStyle(Color.orange)
                            Text("\(streak)").monospacedDigit()
                        }
                        .font(.system(.headline, design: .rounded).weight(.bold))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Color.orange.opacity(0.11), in: Capsule())
                        .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(streak) day streak")
                    } else {
                        let total = daily.ledger.board(day).total
                        HStack(spacing: 12) {
                            ZStack {
                                Circle().fill(.white.opacity(0.16))
                                Image(systemName: "flame.fill")
                                    .font(.system(size: 25, weight: .bold))
                                    .foregroundStyle(Color(red: 1, green: 0.8, blue: 0.28))
                            }.frame(width: 46, height: 46)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(streak == 0 ? "Start a streak" : "\(streak)-day streak")
                                    .font(.system(.title3, design: .rounded).weight(.heavy))
                                Text(total == 0 ? "Two tries per game today" : "\(total) ranked reps today")
                                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                            }.fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                            Image(systemName: "list.number").font(.headline)
                            Image(systemName: "chevron.right").font(.caption.bold())
                        }
                        .padding(14).foregroundStyle(.white)
                        .background(LinearGradient(colors: [Color(red: 0.11, green: 0.23, blue: 0.32), SonaPalette.teal],
                                                   startPoint: .leading, endPoint: .trailing),
                                    in: RoundedRectangle(cornerRadius: 21))
                    }
                }
                .buttonStyle(.plain)
                .accessibilityHint("Open the daily leaderboard")
                .accessibilityIdentifier("daily-arcade")
            }
            .sheet(isPresented: $details) { DailyBoardView(daily: daily).id(daily.owner) }
            .onChange(of: daily.owner) { _ in details = false }
        }
    }
}

private struct DailyBoardView: View {
    let daily: DailyArcadeContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scene
    @State private var showingCheck = false
    @State private var unlocked = false
    @State private var participating = false

    var body: some View {
        SonaNavigation {
            TimelineView(.everyMinute) { tick in
                let day = ArcadeCalendar.day(tick.date)
                let scores = daily.ledger.board(day)
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        streakCard(day)
                        VStack(alignment: .leading, spacing: 7) {
                            Text("Today · \(scores.total) ranked reps")
                                .font(.system(.title2, design: .rounded).weight(.heavy))
                            Text("Your better try in each game counts. After two tries, you can still practice. New tries arrive at midnight.")
                                .font(.subheadline)
                        }
                        if !daily.games.isEmpty {
                            VStack(spacing: 12) {
                                ForEach(daily.games) { game in
                                    row(game, scores)
                                }
                            }
                            .padding().background(.white, in: RoundedRectangle(cornerRadius: 20))
                        }
                        leaderboard(day)
                    }.padding(20).frame(maxWidth: 580).frame(maxWidth: .infinity)
                }
            }
            .foregroundStyle(SonaPalette.ink)
            .background(SonaPalette.paper.ignoresSafeArea())
            .navigationTitle("Daily leaderboard")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .onAppear { participating = daily.ledger.joinsFamilyBoard }
            .onChange(of: scene) { if $0 == .background { showingCheck = false; unlocked = false } }
            .sheet(isPresented: $showingCheck, onDismiss: { unlocked = false }) {
                SonaNavigation {
                    Group {
                        if unlocked {
                            VStack(alignment: .leading, spacing: 20) {
                                Text("Family leaderboard").font(.title2.bold())
                                Text("Compare this player’s ranked reps with other players who join on this device. Only a player number and today’s total are shown. Each profile joins separately.")
                                Toggle("Include this player", isOn: Binding(get: { participating }, set: {
                                    daily.ledger.joinsFamilyBoard = $0
                                    participating = $0
                                }))
                                Spacer()
                            }.padding(24)
                        } else {
                            GrownUpsCodeCheck { unlocked = true }
                        }
                    }
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showingCheck = false } } }
                }
            }
        }
        .tint(SonaPalette.teal)
    }

    private func streakCard(_ day: String) -> some View {
        let days = (0..<7).map { ArcadeCalendar.shift(day, days: $0 - 6) }
        let count = ArcadeCalendar.streak(daily.dates, on: day)
        return VStack(alignment: .leading, spacing: 14) {
            Label(count > 0 ? "\(count)-day streak" : "Your first day starts here", systemImage: "flame.fill")
                .font(.system(.title3, design: .rounded).weight(.heavy))
            HStack(spacing: 5) {
                ForEach(days, id: \.self) { date in
                    VStack(spacing: 7) {
                        Image(systemName: daily.dates.contains(date) ? "checkmark.circle.fill" : "circle")
                            .font(.title2).foregroundStyle(daily.dates.contains(date) ? Color.yellow : Color.white.opacity(0.55))
                        Text(date == day ? "Today" : String(date.suffix(2))).font(.caption.bold())
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(date + (daily.dates.contains(date) ? ", practiced" : ", no reps"))
                }
            }
            Text(daily.dates.contains(day) ? "You practiced today!" : "Say a practice rep in a game or book to light up today.")
                .font(.subheadline)
        }.foregroundStyle(.white).padding(18)
            .background(Color(red: 0.14, green: 0.16, blue: 0.30), in: RoundedRectangle(cornerRadius: 24))
    }

    private func row(_ game: NativeGame, _ scores: ArcadeLedger.Board) -> some View {
        let n = scores.best(game.shippingID)
        return HStack {
            Image(game.cover).resizable().scaledToFill().frame(width: 52, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 12)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(game.title).font(.system(.headline, design: .rounded).bold())
                DailyAttemptsLabel(game: game)
            }
            Spacer()
            Text(n == 0 ? "—" : "\(n) reps").font(.headline).monospacedDigit().foregroundStyle(SonaPalette.teal)
        }
    }

    private func leaderboard(_ day: String) -> some View {
        let family = participating ? daily.standings(day: day) : []
        let days = daily.ledger.history.filter { $0.key <= day }.map { key, board in
            (key == day ? "Today" : String(key.suffix(5)), board.total)
        }
        let rows = family.count > 1 ? family : Array(ArcadeStanding.ranked(days).prefix(5))
        return VStack(alignment: .leading, spacing: 12) {
            Text(family.count > 1 ? "Family · This device" : "My best days").font(.title3.bold())
            if rows.isEmpty { Text("Play a game to set your first record.").font(.subheadline) }
            ForEach(rows) { entry in
                HStack {
                    Text("#\(entry.rank)").font(.headline).foregroundStyle(SonaPalette.teal)
                    Text(entry.id)
                    Spacer()
                    Text("\(entry.reps) reps").bold()
                }
            }
            if daily.household.count > 1 {
                if participating && family.count < 2 {
                    Text("Family rankings appear when two players on this device have joined and played today.")
                        .font(.footnote)
                }
                Button("Family leaderboard settings") { showingCheck = true }
                    .font(.subheadline.bold()).frame(minHeight: 44)
            }
        }.padding().frame(maxWidth: .infinity, alignment: .leading)
            .background(.white, in: RoundedRectangle(cornerRadius: 20))
    }
}
