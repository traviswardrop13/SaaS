/// With `on`, two games are earned and the rest are open from the start. Reps
/// count from anywhere: practice, a book or another game. The daily goal is 30, so a day
/// at the goal opens one game, and a child who does more gets there sooner.
///
/// This is on top of `FamilyLibraryAccess`, which decides what a family has.
struct ArcadeUnlocks: Equatable {
    static let goals: [NativeGame: Int] = [.rise: 30, .dino: 60]

    /// Off: every game is open (Travis, 31 Dec 2026: "leave them all unlocked
    /// for right now"). True brings the locks back, on the locked cards alone.
    static let on = false

    /// Nil before the reps have been read. Nothing is locked on a guess.
    var reps: Int?
    /// Already played, or chosen by the child's speech therapist. Never taken away.
    var kept: Set<String> = []

    func isOpen(_ game: NativeGame) -> Bool { left(game) == 0 }

    func left(_ game: NativeGame) -> Int {
        guard let goal = Self.goals[game], let reps, !kept.contains(game.shippingID) else { return 0 }
        return max(0, goal - reps)
    }
}
