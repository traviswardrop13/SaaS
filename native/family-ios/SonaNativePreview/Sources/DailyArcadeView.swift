import SwiftUI

/// The days a child practiced, for the "days in a row" line on Home.
struct DailyArcadeContext {
    let owner: String
    let dates: Set<String>
    let games: [NativeGame]
    var ledger: ArcadeLedger { ArcadeLedger(owner: owner) }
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
