import Foundation

/// A page is complete only after its spoken turn is saved. The game separates
/// page eight from page nine, even across a restart or a failed mission.
struct DailyStoryProgress: Codable, Equatable {
    private(set) var pagesRead = 0
    private(set) var won = false
    enum Next: Equatable { case read(Int), play, finished }

    var next: Next {
        if pagesRead == DailyStory.gameBreak && !won { return .play }
        return pagesRead == 12 ? .finished : .read(pagesRead)
    }

    mutating func accept(page: Int) {
        guard next == .read(page) else { return }
        pagesRead += 1
    }
    mutating func win() {
        guard next == .play else { return }
        won = true
    }

    var shortcut: String {
        switch next {
        case .read(0): return "Read & play"
        case .read(let index): return "Continue · Page \(index + 1) of 12"
        case .play: return "Play the mission"
        case .finished: return "Complete! New story tomorrow"
        }
    }
}

struct DailyStoryBookmarks {
    private let key: String
    private let defaults: UserDefaults
    private struct Day: Codable {
        let day: String
        var progress: [String: DailyStoryProgress] = [:]
    }

    init(owner: String, defaults: UserDefaults = .standard) {
        key = "sona.daily-story.bookmarks.v1." + owner
        self.defaults = defaults
    }

    func progress(in story: DailyStory) -> DailyStoryProgress {
        dayRecord(story.day).progress[story.id] ?? .init()
    }

    func accept(_ page: Int, in story: DailyStory) {
        change(story) { $0.accept(page: page) }
    }

    func win(_ story: DailyStory) {
        change(story) { $0.win() }
    }

    func erase() { defaults.removeObject(forKey: key) }

    private func dayRecord(_ day: String) -> Day {
        if let data = defaults.data(forKey: key),
           let saved = try? JSONDecoder().decode(Day.self, from: data), saved.day == day { return saved }
        return Day(day: day)
    }
    private func change(_ story: DailyStory, action: (inout DailyStoryProgress) -> Void) {
        var record = dayRecord(story.day)
        var progress = record.progress[story.id] ?? .init()
        let old = progress
        action(&progress)
        guard progress != old else { return }
        record.progress[story.id] = progress
        if let data = try? JSONEncoder().encode(record) { defaults.set(data, forKey: key) }
    }
}

extension DailyStory {
    static func selected(day: String, sound: String, available: [NativeGame]) -> DailyStory? {
        let active = games.filter { available.contains($0) }
        guard !active.isEmpty else { return nil }
        if active.count == games.count { return DailyStory(day: day, sound: sound) }
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3,
              let date = utc.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) else { return nil }
        let ordinal = Int(date.timeIntervalSince1970 / 86400)
        let index = ((ordinal % active.count) + active.count) % active.count
        return DailyStory(day: day, sound: sound, game: active[index], cycleLength: active.count)
    }
}
