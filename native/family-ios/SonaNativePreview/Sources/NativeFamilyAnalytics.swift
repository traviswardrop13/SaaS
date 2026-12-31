import Foundation

/// Anonymous product counts for the native family app.
///
/// The phone never talks to PostHog. It posts a short allow-listed payload to
/// our own `/api/track`, and the server forwards what it recognises. A name,
/// email, age, free text, audio, transcript or practice word cannot leave this
/// file: unlisted events and keys are dropped here, and dropped again on the
/// server. Sending is fire-and-forget. A failed or slow post never waits on
/// setup or play, and never throws into those flows.
enum NativeFamilyAnalytics {
    static let endpoint = URL(string: "https://app.speaksona.com/api/track")!
    static let idKey = "sona.native.analytics-id.v1"
    static let playedDayKey = "sona.native.analytics-played-day.v1"

    static let events: Set<String> = [
        "app_opened", "session ended",
        "onboarding started", "setup step", "onboarding choice",
        "onboarding completed", "onboarding_finished",
        "game opened", "practice started", "practice completed",
        "game started", "game completed", "played today",
        "paywall shown", "plan offered", "plan selected",
        "paywall dismissed", "purchase started", "purchase completed"
    ]
    static let props: Set<String> = [
        "setup_step", "question", "choice", "sound", "game",
        "duration_seconds", "attempts_count", "surface",
        "platform", "environment", "app_version", "app_build", "session_id", "source",
        "plan", "price", "trial", "trial_days"
    ]
    static let plans: Set<String> = ["annual", "weekly", "monthly", "lifetime"]
    static let trials: Set<String> = ["none", "free"]
    static let steps: Set<String> = [
        "welcome", "name", "rachel", "interests", "therapy", "sounds", "demo",
        "minutes", "moment", "companion", "updates", "ready", "remind"
    ]
    /// The speech-therapy question and its answers are left out on purpose: setup
    /// says that answer stays on this phone. Seeing the screen is only a step.
    static let questions: Set<String> = [
        "interests", "sounds", "minutes", "moment", "companion", "updates", "mode"
    ]
    static let choices: Set<String> = [
        "dinosaurs", "music", "sports", "food",
        "3", "5", "10",
        "beforeSchool", "afterSchool", "afterDinner", "flexible",
        "me", "grownup", "sibling", "turns",
        "given", "skipped", "speech", "play",
        "R", "S", "L", "TH", "THV", "P", "B", "M", "N", "T", "D",
        "K", "G", "F", "V", "Z", "SH", "CH", "J"
    ]
    static let games: Set<String> = [
        "slice", "bubbles", "peekaboo", "tiles", "stack", "run", "sprint", "glide", "rise",
        "hoops", "soccer", "dino", "feed", "racecar", "treasure", "space",
        "balloon", "flower", "rocket", "snowman", "train", "stars", "cake",
        "robot", "castle", "pizza"
    ]
    static let sounds: Set<String> = [
        "R", "S", "L", "TH", "THV", "P", "B", "M", "N", "T", "D",
        "K", "G", "F", "V", "Z", "SH", "CH", "J"
    ]
    static let surfaces: Set<String> = [
        "setup", "rewalk", "arcade", "practice", "daily", "home", "store"
    ]

    private static let lock = NSLock()
    private static var sessionID = ""
    private static var sessionStarted: Date?
    private static var onboardingStarted = false
    private static var lastStep = ""
    private static var lastChoices: [String: String] = [:]
    private static var practiceStartedAt: Date?
    private static var practiceSound = ""
    private static var practiceGame = ""
    private static var gameStartedAt: Date?
    private static var gameKey = ""
    private static var gameSound = ""
    private static var gameAttempts = 0
    private static var sessionOpen = false
    private static var paywallVisit = false
    private static var paywallCounted = false
    private static var paywallPurchased = false
    private static var lastPlanSelected = ""
    private static var offeredPlans: Set<String> = []
    private static var purchaseAttemptOpen = false
    private static var paywallSurface = "store"

    static func distinctID(defaults: UserDefaults = .standard) -> String {
        if let held = defaults.string(forKey: idKey), held.range(of: "^[A-Za-z0-9_-]{8,40}$", options: .regularExpression) != nil {
            return held
        }
        let minted = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        defaults.set(minted, forKey: idKey)
        return minted
    }

    /// "production" only for a real App Store install. The relay keeps no third
    /// value, so every other build says "debug".
    ///
    /// Apple names the receipt "sandboxReceipt" for development-signed and
    /// TestFlight builds and "receipt" for the App Store. The name is there
    /// before the file is, so only the name is read. A provisioning profile
    /// also marks a development build, even with no receipt name; App Store
    /// installs carry none. A simulator says "receipt", so it is ruled out first.
    static func environment(bundle: Bundle = .main) -> String {
        #if DEBUG || targetEnvironment(simulator)
        return "debug"
        #else
        if (bundle.bundleIdentifier ?? "").contains("worlds-review") { return "debug" }
        if bundle.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt" { return "debug" }
        if bundle.url(forResource: "embedded", withExtension: "mobileprovision") != nil { return "debug" }
        return "production"
        #endif
    }

    static func appVersion(bundle: Bundle = .main) -> String {
        String((bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "").prefix(40))
    }

    static func appBuild(bundle: Bundle = .main) -> String {
        String((bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "").prefix(40))
    }

    /// Drop anything the dashboard is not allowed to see. Tests call this
    /// without touching the network.
    static func sanitize(event: String, properties: [String: Any]) -> [String: Any]? {
        guard events.contains(event) else { return nil }
        var clean: [String: Any] = [:]
        for (key, raw) in properties {
            guard props.contains(key) else { continue }
            if let number = raw as? Int {
                clean[key] = max(0, min(100_000, number))
            } else if let number = raw as? Double, number.isFinite {
                clean[key] = max(0, min(100_000, Int(number.rounded())))
            } else if let text = raw as? String {
                let value = String(text.prefix(40))
                switch key {
                case "setup_step": if steps.contains(value) { clean[key] = value }
                case "question": if questions.contains(value) { clean[key] = value }
                case "choice": if choices.contains(value) { clean[key] = value }
                case "sound": if sounds.contains(value) { clean[key] = value }
                case "game": if games.contains(value) { clean[key] = value }
                case "surface": if surfaces.contains(value) { clean[key] = value }
                case "plan": if plans.contains(value) { clean[key] = value }
                case "trial": if trials.contains(value) { clean[key] = value }
                case "price": if priceOK(value) { clean[key] = value }
                case "platform": if value == "ios-native" { clean[key] = value }
                case "environment": if value == "debug" || value == "production" { clean[key] = value }
                case "source": if value == "family-ios" { clean[key] = value }
                case "session_id", "app_version", "app_build":
                    if value.range(of: "^[A-Za-z0-9._-]{1,40}$", options: .regularExpression) != nil { clean[key] = value }
                default: break
                }
            }
        }
        return clean
    }

    /// Storefront prices vary by country. Keep a short price-shaped string and
    /// refuse anything that could carry a name, email or receipt.
    static func priceOK(_ value: String) -> Bool {
        guard (1...40).contains(value.count),
              value.unicodeScalars.contains(where: { CharacterSet.decimalDigits.contains($0) }) else { return false }
        let marks = CharacterSet(charactersIn: ".,-+'\u{00a0}\u{202f}\u{066b}\u{066c}")
        return value.unicodeScalars.allSatisfy { scalar in
            CharacterSet.letters.contains(scalar)
                || CharacterSet.decimalDigits.contains(scalar)
                || CharacterSet.whitespaces.contains(scalar)
                || marks.contains(scalar)
                || scalar.properties.generalCategory == .currencySymbol
        }
    }

    static func trialDays(count: Int, unit: String) -> Int {
        if unit == "week" { return max(0, count) * 7 }
        if unit == "day" { return max(0, count) }
        return 0
    }

    static func capture(_ event: String, _ properties: [String: Any] = [:],
                        defaults: UserDefaults = .standard,
                        send: ((URLRequest) -> Void)? = nil) {
        var payload = properties
        payload["platform"] = "ios-native"
        payload["source"] = "family-ios"
        payload["environment"] = environment()
        payload["app_version"] = appVersion()
        payload["app_build"] = appBuild()
        lock.lock()
        if sessionID.isEmpty { sessionID = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased() }
        payload["session_id"] = sessionID
        lock.unlock()
        guard let clean = sanitize(event: event, properties: payload) else { return }
        let body: [String: Any] = ["e": event, "fid": distinctID(defaults: defaults), "p": clean]
        guard JSONSerialization.isValidJSONObject(body),
              let data = try? JSONSerialization.data(withJSONObject: body) else { return }
        var request = URLRequest(url: endpoint, timeoutInterval: 4)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = data
        if let send { send(request); return }
        URLSession.shared.dataTask(with: request) { _, _, _ in }.resume()
    }

    static func sessionBecameActive() {
        lock.lock()
        let already = sessionOpen
        if !already {
            sessionOpen = true
            sessionID = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
            sessionStarted = Date()
        }
        lock.unlock()
        if !already { capture("app_opened", ["surface": "home"]) }
    }

    static func sessionEnteredBackground() {
        lock.lock()
        let started = sessionStarted
        let open = sessionOpen
        sessionOpen = false
        sessionStarted = nil
        lock.unlock()
        guard open, let started else { return }
        let seconds = max(0, Int(Date().timeIntervalSince(started).rounded()))
        capture("session ended", ["duration_seconds": seconds, "surface": "home"])
    }

    static func setupAppeared(rewalk: Bool) {
        lock.lock()
        let first = !onboardingStarted
        onboardingStarted = true
        lastStep = ""
        lastChoices = [:]
        lock.unlock()
        if first { capture("onboarding started", ["surface": rewalk ? "rewalk" : "setup"]) }
    }

    static func setupLeft() {
        lock.lock()
        onboardingStarted = false
        lastStep = ""
        lock.unlock()
    }

    static func setupStep(_ step: String, rewalk: Bool) {
        lock.lock()
        let changed = lastStep != step
        lastStep = step
        lock.unlock()
        guard changed else { return }
        capture("setup step", ["setup_step": step, "surface": rewalk ? "rewalk" : "setup"])
    }

    static func setupChoice(question: String, choice: String, rewalk: Bool) {
        lock.lock()
        let previous = lastChoices[question]
        lastChoices[question] = choice
        lock.unlock()
        guard previous != choice else { return }
        capture("onboarding choice", [
            "question": question, "choice": choice,
            "surface": rewalk ? "rewalk" : "setup"
        ])
    }

    static func noteSounds(_ picked: [String], mode: String, rewalk: Bool) {
        if mode == "play" {
            setupChoice(question: "mode", choice: "play", rewalk: rewalk)
            return
        }
        let allowed = picked.filter { sounds.contains($0) }.sorted()
        guard !allowed.isEmpty else { return }
        setupChoice(question: "mode", choice: "speech", rewalk: rewalk)
        lock.lock()
        let previous = lastChoices["sounds"]
        let joined = allowed.joined(separator: ",")
        lastChoices["sounds"] = joined
        lock.unlock()
        guard previous != joined else { return }
        if allowed.isEmpty {
            capture("onboarding choice", [
                "question": "sounds", "choice": "skipped",
                "surface": rewalk ? "rewalk" : "setup"
            ])
            return
        }
        for sound in allowed {
            capture("onboarding choice", [
                "question": "sounds", "choice": sound,
                "surface": rewalk ? "rewalk" : "setup"
            ])
        }
    }

    static func onboardingCompleted(rewalk: Bool) {
        let surface = rewalk ? "rewalk" : "setup"
        capture("onboarding completed", ["surface": surface])
        capture("onboarding_finished", ["surface": surface])
        lock.lock()
        onboardingStarted = false
        lastStep = ""
        lastChoices = [:]
        lock.unlock()
    }

    static func gameOpened(_ game: String, surface: String) {
        capture("game opened", ["game": game, "surface": surface])
    }

    static func practiceStarted(game: String?, sound: String?, surface: String) {
        lock.lock()
        practiceStartedAt = Date()
        practiceGame = game ?? ""
        practiceSound = sound ?? ""
        lock.unlock()
        var props: [String: Any] = ["surface": surface]
        if let game, games.contains(game) { props["game"] = game }
        if let sound, sounds.contains(sound) { props["sound"] = sound }
        capture("practice started", props)
    }

    static func practiceCompleted(game: String?, sound: String?, attempts: Int, surface: String) {
        lock.lock()
        let started = practiceStartedAt
        practiceStartedAt = nil
        lock.unlock()
        var props: [String: Any] = ["surface": surface, "attempts_count": max(0, attempts)]
        if let started { props["duration_seconds"] = max(0, Int(Date().timeIntervalSince(started).rounded())) }
        if let game, games.contains(game) { props["game"] = game }
        if let sound, sounds.contains(sound) { props["sound"] = sound }
        capture("practice completed", props)
        markPlayedToday()
    }

    static func gameStarted(game: String, sound: String?, surface: String) {
        lock.lock()
        gameStartedAt = Date()
        gameKey = game
        gameSound = sound ?? ""
        gameAttempts = 0
        lock.unlock()
        var props: [String: Any] = ["game": game, "surface": surface]
        if let sound, sounds.contains(sound) { props["sound"] = sound }
        capture("game started", props)
    }

    static func gameAttempt() {
        lock.lock()
        gameAttempts += 1
        lock.unlock()
    }

    static func gameCompleted(surface: String) {
        lock.lock()
        let started = gameStartedAt
        let game = gameKey
        let sound = gameSound
        let attempts = gameAttempts
        gameStartedAt = nil
        gameKey = ""
        gameSound = ""
        gameAttempts = 0
        lock.unlock()
        guard games.contains(game) else { return }
        var props: [String: Any] = [
            "game": game, "surface": surface, "attempts_count": attempts
        ]
        if let started { props["duration_seconds"] = max(0, Int(Date().timeIntervalSince(started).rounded())) }
        if sounds.contains(sound) { props["sound"] = sound }
        capture("game completed", props)
        markPlayedToday()
    }

    static func markPlayedToday(defaults: UserDefaults = .standard, now: Date = Date()) {
        let day = ISO8601DateFormatter.string(from: now, timeZone: .current, formatOptions: [.withFullDate])
        if defaults.string(forKey: playedDayKey) == day { return }
        defaults.set(day, forKey: playedDayKey)
        capture("played today", ["surface": "home"], defaults: defaults)
    }

    static func paywallAppeared(surface: String) {
        lock.lock()
        paywallVisit = true
        paywallCounted = false
        paywallPurchased = false
        lastPlanSelected = ""
        offeredPlans = []
        purchaseAttemptOpen = false
        paywallSurface = surfaces.contains(surface) ? surface : "store"
        lock.unlock()
    }

    /// Count the visit once, after the storefront has actually loaded offers.
    static func paywallLoaded(offers: [(plan: String, price: String, trial: String, trialDays: Int)],
                              selected: (plan: String, price: String, trial: String, trialDays: Int)?,
                              surface: String) {
        guard let selected, plans.contains(selected.plan) else { return }
        lock.lock()
        let first = paywallVisit && !paywallCounted
        if first { paywallCounted = true }
        let door = surfaces.contains(surface) ? surface : paywallSurface
        lock.unlock()
        guard first else { return }
        capture("paywall shown", paywallProps(selected, surface: door))
        for offer in offers {
            lock.lock()
            let fresh = offeredPlans.insert(offer.plan).inserted
            lock.unlock()
            guard fresh, plans.contains(offer.plan) else { continue }
            capture("plan offered", paywallProps(offer, surface: door))
        }
        planSelected(selected, surface: door)
    }

    /// Nothing is selected before "paywall shown". That call then counts the
    /// default plan itself, so hearing of it from the screen adds nothing.
    static func planSelected(_ offer: (plan: String, price: String, trial: String, trialDays: Int), surface: String) {
        guard plans.contains(offer.plan) else { return }
        lock.lock()
        let changed = paywallVisit && paywallCounted && lastPlanSelected != offer.plan
        if changed { lastPlanSelected = offer.plan }
        let door = surfaces.contains(surface) ? surface : paywallSurface
        lock.unlock()
        guard changed else { return }
        capture("plan selected", paywallProps(offer, surface: door))
    }

    static func purchaseAttemptEnded() {
        lock.lock()
        purchaseAttemptOpen = false
        lock.unlock()
    }

    static func purchaseStarted(_ offer: (plan: String, price: String, trial: String, trialDays: Int), surface: String) {
        lock.lock()
        let first = !purchaseAttemptOpen
        if first { purchaseAttemptOpen = true }
        let door = surfaces.contains(surface) ? surface : paywallSurface
        lock.unlock()
        guard first, plans.contains(offer.plan) else { return }
        capture("purchase started", paywallProps(offer, surface: door))
    }

    /// Only a verified successful purchase. Restore, cancel and pending do not count.
    static func purchaseCompleted(_ offer: (plan: String, price: String, trial: String, trialDays: Int), surface: String) {
        lock.lock()
        let first = !paywallPurchased
        if first { paywallPurchased = true }
        let door = surfaces.contains(surface) ? surface : paywallSurface
        lock.unlock()
        guard first, plans.contains(offer.plan) else { return }
        capture("purchase completed", paywallProps(offer, surface: door))
    }

    static func paywallLeft() {
        lock.lock()
        let shown = paywallCounted
        let bought = paywallPurchased
        let plan = lastPlanSelected
        let door = paywallSurface
        paywallVisit = false
        paywallCounted = false
        paywallPurchased = false
        lastPlanSelected = ""
        offeredPlans = []
        purchaseAttemptOpen = false
        lock.unlock()
        guard shown, !bought else { return }
        var props: [String: Any] = ["surface": door]
        if plans.contains(plan) { props["plan"] = plan }
        capture("paywall dismissed", props)
    }

    private static func paywallProps(_ offer: (plan: String, price: String, trial: String, trialDays: Int),
                                     surface: String) -> [String: Any] {
        var props: [String: Any] = [
            "plan": offer.plan,
            "trial": trials.contains(offer.trial) ? offer.trial : "none",
            "trial_days": max(0, offer.trialDays),
            "surface": surface
        ]
        if priceOK(offer.price) { props["price"] = offer.price }
        return props
    }
}
