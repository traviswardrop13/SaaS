import Foundation

/// How far a child is in Today's story: the page they are on, then the game.
struct DailyStoryProgress: Codable, Equatable {
    private(set) var page = 0
    private(set) var read = false
    private(set) var played = false
    enum Next: Equatable { case read(Int), play, finished }

    func next(in story: DailyStory) -> Next {
        if !read { return .read(page) }
        return played || story.game == nil ? .finished : .play
    }

    mutating func turn(to page: Int) { if !read { self.page = max(0, page) } }
    mutating func finishReading() { read = true }
    mutating func finishGame() { if read { played = true } }
}

struct DailyStoryBookmarks {
    private let key, oldKey: String
    private let defaults: UserDefaults
    private struct Day: Codable {
        let day: String
        var progress: [String: DailyStoryProgress] = [:]
    }

    init(owner: String, defaults: UserDefaults = .standard) {
        // v1 held the daily adventures, whose pages mean nothing here.
        oldKey = "sona.daily-story.bookmarks.v1." + owner
        key = "sona.daily-story.bookmarks.v2." + owner
        self.defaults = defaults
    }

    func progress(in story: DailyStory) -> DailyStoryProgress {
        dayRecord(story.day).progress[story.id] ?? .init()
    }
    func next(in story: DailyStory) -> DailyStoryProgress.Next { progress(in: story).next(in: story) }

    func turn(to page: Int, in story: DailyStory) { change(story) { $0.turn(to: page) } }
    func finishReading(_ story: DailyStory) { change(story) { $0.finishReading() } }
    func finishGame(_ story: DailyStory) { change(story) { $0.finishGame() } }

    func erase() {
        defaults.removeObject(forKey: key)
        defaults.removeObject(forKey: oldKey)
    }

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
        defaults.removeObject(forKey: oldKey)
    }
}
