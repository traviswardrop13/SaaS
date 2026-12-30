import Foundation
import CryptoKit

/// A different roster, device preview, origin or child slot has its own shelf.
/// None of this identity is part of the generation request.
struct StudioOwner: Equatable {
    let origin, slot, fingerprint: String
    let preview: Bool

    var file: String {
        let key = [origin, slot, fingerprint, String(preview)].joined(separator: "\n")
        return SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined() + ".json"
    }
}

/// Where Studio keeps a child's work. In every build, because a phone updated
/// from a version with Studio still holds these files when a child is removed.
enum StudioFiles {
    static var root: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SonaStudio", isDirectory: true)
    }

    static func art(_ owner: StudioOwner, in root: URL) -> URL {
        root.appendingPathComponent(owner.file + ".art", isDirectory: true)
    }

    /// The private art and journey folder first, then the shelf itself.
    static func erase(_ owner: StudioOwner, in root: URL = StudioFiles.root) throws {
        try removeIfPresent(art(owner, in: root))
        try removeIfPresent(root.appendingPathComponent(owner.file))
    }

    static func removeIfPresent(_ url: URL) throws {
        do { try FileManager.default.removeItem(at: url) }
        catch CocoaError.fileNoSuchFile { return }
    }
}

#if DEBUG || SONA_STUDIO
import Combine
import ImageIO

struct StudioConnection: Equatable {
    let ticket, code: String
}

struct StudioContext: Equatable {
    let owner: StudioOwner
    let connection: StudioConnection?
}

struct StudioFocus: Equatable {
    let sound, position: String
    let assignedWords: [String]

    // Part of the in-memory presentation identity only. A new assignment
    // with the same words must invalidate a gate from the previous one.
    struct Assignment: Equatable {
        let id, start, due: String
    }
    var assignment: Assignment? = nil

    func covers(_ day: String) -> Bool {
        guard let assignment else { return true }
        return (assignment.start.isEmpty || assignment.start <= day) &&
            (assignment.due.isEmpty || day <= assignment.due)
    }

    func acceptsCredit(for item: StudioActivity, gameID: String, sound: String, day: String) -> Bool {
        covers(day) && shows(item) && sound == item.sound &&
            gameID == (item.kind == "book" ? "book" : "studio")
    }

    // Games use the existing spoken-word selection when the target position
    // changes. A book's printed words cannot be swapped out independently.
    // A draft may choose any word in the target's initial sound bank. A
    // clinician's custom list stays on this device and cannot be sent as a
    // request for the model to fill in. Games take their cues from the plan.
    func allowsCreation(_ brief: StudioBrief) -> Bool {
        allowsCreation(kind: brief.kind, sound: brief.sound)
    }

    func allowsCreation(kind: String, sound: String) -> Bool {
        guard kind == "book" else { return true }
        guard position.isEmpty || position == "i" || position == "mix" else { return false }
        if assignedWords.isEmpty { return true }
        let allowed = Set(assignedWords.map { $0.lowercased() })
        guard let bank = StudioCatalog.shared.words[sound] else { return false }
        return bank.allSatisfy { allowed.contains($0.word) }
    }

    func shows(_ item: StudioActivity) -> Bool {
        guard sound.isEmpty || item.sound == sound else { return false }
        if item.kind == "game" { return true }
        guard position.isEmpty || position == "i" || position == "mix" else { return false }
        return assignedWords.isEmpty || item.steps.allSatisfy { step in
            assignedWords.contains { $0.lowercased() == step.word }
        }
    }
}

struct StudioCreation {
    let activity: StudioActivity
    let source: String
}

enum StudioFailure: LocalizedError {
    case changed, full, unavailable, login, storage, invalid, subscription, limit

    var errorDescription: String? {
        switch self {
        case .changed: return "The active child changed. Reopen Sona Studio for the child you want."
        case .full: return "This child has 16 saved activities. Remove one to make room."
        case .unavailable: return "Sona Studio couldn’t connect. Check your connection and try again."
        case .login: return "Log in again with your therapist invitation to see shared activities."
        case .storage: return "Sona couldn’t open this child’s saved activities. Try again after unlocking your phone."
        case .invalid: return "Sona couldn’t check that activity. Try making it again."
        case .subscription: return "Sona couldn’t verify your Apple purchase for online writing. Restore Premium or create on this device."
        case .limit: return "The Studio creation limit has been reached. You can still play saved activities."
        }
    }
}

protocol StudioRemote {
    func create(_ brief: StudioBrief, transaction: String) async throws -> StudioCreation
    func fetch(_ connection: StudioConnection) async throws -> [StudioActivity]
}

struct StudioOriginalBuild {
    let activity: StudioActivity
    let usage: StudioOriginalUsage
}

enum StudioOriginalFailure: LocalizedError {
    case idea, review, disabled, response, ineligible
    var errorDescription: String? {
        switch self {
        case .idea: return "Write a short idea about an imaginary place, character or challenge. Leave out real names, personal details and links."
        case .review: return "This draft didn’t pass the story or play checks. Nothing was saved. Try a simpler request."
        case .disabled: return "Sona’s online writer is unavailable. Try again later or use the offline builder in Studio."
        case .response: return "Sona couldn’t verify the new draft. Nothing was saved."
        case .ineligible: return "This sound or activity doesn’t fit the current practice plan. Choose another before creating."
        }
    }
}

protocol StudioOriginalRemote: StudioRemote {
    func createOriginal(_ original: StudioOriginalBrief, transaction: String) async throws -> StudioOriginalBuild
}

/// StoreKit proof goes exclusively to the parent endpoint. A family login
/// fetches published activities without transmitting homework or progress.
struct StudioAPI: StudioOriginalRemote {
    private static let host = "https://app.speaksona.com"
    private struct ParentBody: Encodable { let transaction: String; let brief: StudioBrief }
    private struct OriginalBody: Encodable {
        let transaction: String
        let original: StudioOriginalBrief
        let wordPack: String?
    }
    private struct OriginalReply: Decodable {
        let ok: Bool
        let activity: StudioActivity
        let source: String
        let usage: StudioOriginalUsage
    }
    private struct FamilyBody: Encodable { let ticket, code: String }
    private struct ParentReply: Decodable { let ok: Bool; let activity: StudioActivity; let source: String }
    private struct FamilyReply: Decodable { let ok: Bool; let activities: [StudioActivity] }
    #if DEBUG && STUDIO_LIFECYCLE_FIXTURES
    // The isolated lifecycle binary has no URLSession path. This alternate
    // transport is never compiled into the review app or into a store build.
    private let fixture: (URLRequest) async throws -> (Data,URLResponse)
    init(fixture: @escaping (URLRequest) async throws -> (Data,URLResponse) = { _ in
        fatalError("A lifecycle fixture is required")
    }) { self.fixture = fixture }
    #else
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        return URLSession(configuration: config)
    }()

    private final class NoRedirect: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    #endif

    private static func request<Body: Encodable>(_ path: String, _ body: Body) throws -> URLRequest {
        var request = URLRequest(url: URL(string: host + path)!)
        request.httpMethod = "POST"
        request.timeoutInterval = path == "/api/studio" ? 48 : 35
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.httpShouldHandleCookies = false
        request.setValue(host, forHTTPHeaderField: "Origin")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(body)
        return request
    }

    static func parentRequest(_ brief: StudioBrief, transaction: String) throws -> URLRequest {
        guard !transaction.isEmpty else { throw StudioFailure.subscription }
        let catalog = StudioCatalog.shared
        let tags = Set(catalog.interests.map(\.tag))
        guard ["game", "book"].contains(brief.kind), catalog.words[brief.sound] != nil,
              brief.hasValidDesign, [4, 6].contains(brief.length),
              ["silly", "calm", "adventure"].contains(brief.tone), (0...99).contains(brief.revision),
              (1...5).contains(brief.interests.count), Set(brief.interests).count == brief.interests.count,
              brief.interests.allSatisfy(tags.contains)
        else { throw StudioFailure.invalid }
        return try request("/api/studio", ParentBody(transaction: transaction, brief: brief))
    }

    // The only parent request where the adult explicitly approves sending
    // creative text. No full conversation or household profile is attached.
    private static func checkOriginal(_ original: StudioOriginalBrief, transaction: String) throws {
        guard !transaction.isEmpty else { throw StudioFailure.subscription }
        guard StudioOriginal.validate(original) else { throw StudioOriginalFailure.idea }
    }

    static func originalRequest(_ original: StudioOriginalBrief, transaction: String) throws -> URLRequest {
        try checkOriginal(original,transaction:transaction)
        // A revision keeps its original targets. Only send canonical words
        // shown at review, never local indices, assignments or shelf history.
        var pack: String?
        if original.localSet != 0 {
            let groups = StudioWordRotation.groups(original.sound)
            guard original.length == 4, groups.indices.contains(original.localSet) else { throw StudioFailure.invalid }
            let targets = groups[original.localSet].map(\.word)
            guard targets.count == 4, Set(targets).count == 4,
                  StudioOriginal.words(original).prefix(4).elementsEqual(targets) else { throw StudioFailure.invalid }
            pack = targets.joined(separator: "-")
        }
        let body = OriginalBody(transaction: transaction, original: original, wordPack: pack)
        var message = try request("/api/studio", body)
        message.timeoutInterval = 160
        return message
    }

    static func familyRequest(_ link: StudioConnection) throws -> URLRequest {
        guard !link.code.isEmpty, !link.ticket.isEmpty else { throw StudioFailure.login }
        return try request("/api/family/studio", FamilyBody(ticket: link.ticket, code: link.code))
    }

    private enum Transport: Error { case unknown }
    private func postBytes(_ request: URLRequest, family: Bool, original: Bool,
                           job: Bool = false) async throws -> (Int, Data) {
        try Task.checkCancellation()
        let data: Data, response: URLResponse
        do {
            #if DEBUG && STUDIO_LIFECYCLE_FIXTURES
            (data, response) = try await fixture(request)
            #else
            (data, response) = try await Self.session.data(for: request, delegate: NoRedirect())
            #endif
        } catch {
            try Task.checkCancellation()
            if error is CancellationError || (error as? URLError)?.code == .cancelled { throw CancellationError() }
            if job { throw Transport.unknown }
            throw StudioFailure.unavailable
        }
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse, http.url == request.url else { throw StudioFailure.unavailable }
        if job && [500,502,504].contains(http.statusCode) { throw Transport.unknown }
        switch http.statusCode {
        case 200: break
        case 202 where job: break
        case 503 where job:
            guard data.count<=40*1024 else { throw Transport.unknown }
        case 401, 402, 403: throw family ? StudioFailure.login : StudioFailure.subscription
        case 429: throw StudioFailure.limit
        case 400 where original: throw StudioOriginalFailure.idea
        case 422 where original: throw StudioOriginalFailure.review
        case 404 where original, 503 where original: throw StudioOriginalFailure.disabled
        default: throw StudioFailure.unavailable
        }
        // Eight 32 KiB family originals plus the JSON envelope.
        let byteLimit = family ? 280 * 1024 : original ? 40 * 1024 : 128_000
        guard data.count <= byteLimit else { throw StudioFailure.invalid }
        return (http.statusCode,data)
    }

    private func post<Reply: Decodable>(_ request: URLRequest, family: Bool, original: Bool = false) async throws -> Reply {
        let (_,data) = try await postBytes(request, family:family, original:original)
        guard let reply = try? JSONDecoder().decode(Reply.self, from:data) else { throw StudioFailure.invalid }
        return reply
    }

    #if SONA_STUDIO_JOBS
    private struct JobBody: Encodable {
        let action, jobId, transaction:String
        let original:StudioOriginalBrief?
    }

    private struct JobReply: Decodable {
        let ok:Bool
        let jobId, state:String
        let retryAfter:Int?
    }

    // A single adult approval generates a single ID. After the first network
    // write only poll. Even if that response disappears, never create a
    // second paid build or send its text again. No task or ID goes to disk.
    private func buildJob(_ original:StudioOriginalBrief, transaction:String) async throws -> OriginalReply {
        try Self.checkOriginal(original,transaction:transaction)
        let id=UUID().uuidString
        let deadline=ProcessInfo.processInfo.systemUptime+360
        var delay=5, failures=0
        for index in 0..<73 {
            try Task.checkCancellation()
            if index>0 {
                #if DEBUG && STUDIO_LIFECYCLE_FIXTURES
                await Task.yield()
                #else
                try await Task.sleep(nanoseconds:UInt64(delay)*1_000_000_000)
                #endif
            }
            let remaining=deadline-ProcessInfo.processInfo.systemUptime
            guard remaining>1 else { break }
            let body=JobBody(action:index==0 ? "create":"status",jobId:id,
                             transaction:transaction,original:index==0 ? original:nil)
            var request=try Self.request("/api/studio/jobs",body)
            request.timeoutInterval=min(remaining,35)
            let response:(Int,Data)
            do {
                response=try await postBytes(request,family:false,original:true,job:true)
                if response.0==503 {
                    // A marked failure is final. A gateway may have lost the
                    // response after the server already accepted the job.
                    guard let known=try? JSONDecoder().decode(JobReply.self,from:response.1),
                          known.jobId==id, !known.ok, known.state=="failed" else { throw Transport.unknown }
                    throw StudioOriginalFailure.disabled
                }
            } catch Transport.unknown {
                failures+=1
                guard failures<=3 else { throw StudioFailure.unavailable }
                delay=min(15,5*failures)
                continue
            }
            failures=0
            guard let envelope=try? JSONDecoder().decode(JobReply.self,from:response.1),
                  envelope.ok, envelope.jobId==id else { throw StudioOriginalFailure.response }
            if response.0==202 {
                guard ["queued","running"].contains(envelope.state),
                      let retry=envelope.retryAfter, (1...30).contains(retry)
                else { throw StudioOriginalFailure.response }
                delay=max(5,retry)
                continue
            }
            guard envelope.state=="ready",
                  let result=try? JSONDecoder().decode(OriginalReply.self,from:response.1)
            else { throw StudioOriginalFailure.response }
            return result
        }
        throw StudioFailure.unavailable
    }
    #endif

    func create(_ brief: StudioBrief, transaction: String) async throws -> StudioCreation {
        let reply: ParentReply = try await post(Self.parentRequest(brief, transaction: transaction), family: false)
        guard reply.ok, ["ai", "guided"].contains(reply.source), reply.activity.isValid,
              reply.activity.sound == brief.sound, reply.activity.kind == brief.kind,
              reply.activity.play == brief.play, reply.activity.design == brief.design,
              brief.matchesRoute(reply.activity),
              reply.activity.interests == brief.interests, reply.activity.steps.count == brief.length else { throw StudioFailure.invalid }
        return StudioCreation(activity: reply.activity, source: reply.source)
    }

    func createOriginal(_ original: StudioOriginalBrief, transaction: String) async throws -> StudioOriginalBuild {
        #if SONA_STUDIO_JOBS
        let reply = try await buildJob(original,transaction:transaction)
        #else
        let reply: OriginalReply = try await post(Self.originalRequest(original, transaction:transaction),
                                                  family:false, original:true)
        #endif
        let item = reply.activity
        guard reply.ok, reply.source == "ai", item.isOriginal, item.isValid,
              item.kind == original.kind, item.sound == original.sound, item.steps.count == original.length,
              reply.usage.inputTokens >= 0, reply.usage.outputTokens > 0, reply.usage.estimatedMicros >= 0,
              let draft = StudioOriginal.manuscript(item),
              StudioOriginal.compile(original,draft,id:item.id) == item else { throw StudioOriginalFailure.response }
        return StudioOriginalBuild(activity:item,usage:reply.usage)
    }

    func fetch(_ link: StudioConnection) async throws -> [StudioActivity] {
        let reply: FamilyReply = try await post(Self.familyRequest(link), family: true)
        guard reply.ok else { throw StudioFailure.unavailable }
        return reply.activities
    }
}

/// Only a capability for the current copy of an activity. Never persisted.
/// The same UUID can exist on a family shelf and in a therapist's assignment.
struct StudioPassportSeat: Equatable, Identifiable {
    let activity: StudioActivity
    let borrowed: Bool
    let id: UUID
    fileprivate init(activity: StudioActivity, borrowed: Bool, id: UUID) {
        self.activity = activity
        self.borrowed = borrowed
        self.id = id
    }
}

extension StudioActivity {
    var islandPictures: [String] {
        var used = Set<String>()
        let colored = route.indices.filter { route[$0] == "color" }.map { picture(at:$0) }
        let motifs = steps.compactMap { $0.scene?.motif } + interests.compactMap { StudioDesign.pictures[$0] }
        return Array((colored + motifs + [worldDesign.vehicle]).filter { used.insert($0).inserted }.prefix(6))
    }
}

enum StudioDecoration {
    case feature(Int)
    case sky(Int)
    case place(Int, at: Int)
}

struct StudioPassportPage: Codable, Equatable {
    static let thresholds = [1, 2, 4, 6, 9, 12]
    static let bonusCosts = [1, 4, 9]
    static let skyCosts = [0, 2, 6]
    static let maximum = 99
    private(set) var stars = 0
    private(set) var featured = 0
    private(set) var display = [-1, -1, -1]
    private(set) var sky = 0
    private(set) var wins = [0, 0, 0]

    var treasures: Int { Self.thresholds.prefix { $0 <= stars }.count }
    var isValid: Bool {
        let placed = display.filter { $0 >= 0 }
        return (1...Self.maximum).contains(stars) && (0..<6).contains(featured) &&
            display.count == 3 && display.allSatisfy { (-1..<treasures).contains($0) } &&
            Set(placed).count == placed.count &&
            Self.skyCosts.indices.contains(sky) && Self.skyCosts[sky] <= stars &&
            wins.count == Self.bonusCosts.count && wins.indices.allSatisfy {
                (0...Self.maximum).contains(wins[$0]) && (wins[$0] == 0 || stars >= Self.bonusCosts[$0])
            }
    }

    fileprivate mutating func earn() {
        let previous = treasures
        stars = min(stars + 1, Self.maximum)
        if previous != treasures, let slot = display.firstIndex(of: -1) { display[slot] = previous }
    }

    fileprivate mutating func apply(_ change: StudioDecoration) -> Bool {
        guard stars > 0 else { return false }
        switch change {
        case .feature(let index):
            guard (0..<6).contains(index) else { return false }
            featured = index
        case .sky(let value):
            guard Self.skyCosts.indices.contains(value), stars >= Self.skyCosts[value] else { return false }
            sky = value
        case .place(let prize, let slot):
            guard (-1..<treasures).contains(prize), display.indices.contains(slot) else { return false }
            if prize >= 0, let existing = display.firstIndex(of:prize) { display.swapAt(existing,slot) }
            else { display[slot] = prize }
        }
        return true
    }

    fileprivate mutating func finish(_ index: Int) -> Bool {
        guard wins.indices.contains(index), stars >= Self.bonusCosts[index] else { return false }
        wins[index] = min(wins[index] + 1, Self.maximum)
        return true
    }
}

enum StudioPassportPreference {
    case pin([String])
    case remember(Bool)
    case forget
}

/// Local, bounded by the 16 saved activities. No independent list of titles,
/// words, children, transcripts, speech results, dates or credentials.
struct StudioPassport: Codable, Equatable {
    fileprivate(set) var remembers = true
    fileprivate(set) var pins: [String] = []
    fileprivate(set) var pages: [String: StudioPassportPage] = [:]
    fileprivate(set) var recent: [String] = []

    fileprivate static func accepts(_ tags: [String]) -> Bool {
        let safe = Set(StudioCatalog.shared.interests.map(\.tag))
        return tags.count <= 5 && Set(tags).count == tags.count && tags.allSatisfy(safe.contains)
    }

    fileprivate func keeping(_ ids: Set<String>) -> Self {
        var copy = self
        if !Self.accepts(copy.pins) || !remembers { copy.pins = [] }
        copy.pages = pages.filter { ids.contains($0.key) && $0.value.isValid }
        var used = Set<String>()
        copy.recent = recent.filter { copy.pages[$0] != nil && used.insert($0).inserted }
        copy.recent.append(contentsOf:copy.pages.keys.filter { !used.contains($0) }.sorted())
        return copy
    }

    fileprivate var onDisk: Self { remembers ? self : StudioPassport(remembers:false) }

    func favorites(in items: [StudioActivity]) -> [String] {
        guard remembers else { return [] }
        if !pins.isEmpty { return pins }
        var ranking: [String: Int] = [:], order: [String] = []
        for id in recent {
            // Scripted activities have no catalog theme to recommend.
            guard let page = pages[id], let item = items.first(where: { $0.id == id }), !item.isOriginal else { continue }
            for (i, tag) in item.interests.enumerated() {
                if ranking[tag] == nil { order.append(tag) }
                // Several short adventures count, too. One old favorite should
                // never drown out a new theme indefinitely.
                ranking[tag,default:0] += min(page.stars,12) * (i == 0 ? 2 : 1)
            }
        }
        return Array(order.sorted { ranking[$0,default:0] > ranking[$1,default:0] }.prefix(5))
    }

    /// Composer text is a local, editable draft. Only controlled vocabulary
    /// enters it. No API call is made when a suggestion is selected.
    func suggestion(in items: [StudioActivity]) -> String? {
        let favorites = favorites(in:items)
        guard let primary = favorites.first else { return nil }
        let themes: String
        if let final = favorites.last, favorites.count > 1 {
            let connector = favorites.count == 2 ? " and " : ", and "
            themes = favorites.dropLast().joined(separator:", ") + connector + final
        } else { themes = primary }
        let last = recent.compactMap { id in items.first { $0.id == id && !$0.isOriginal && $0.interests.contains(primary) } }.first
        if last?.kind == "book" { return "Make a playful world with \(themes). Give us a rescue mission!" }
        if last?.play == "color" { return "Make a silly storybook about \(themes) with two endings." }
        if last?.play == "world" { return "Make a cozy coloring book about \(themes)." }
        return "Build a world with \(themes). Give us a six-stop adventure!"
    }
}

// One local file per owner, so removing an activity, its paints and its
// island is atomic. Therapist activities, their paints and their progress
// remain in memory for the current connection only.
typealias StudioPaints = [String: [String: Int]]
private struct StudioArchive: Codable {
    let activities: [StudioActivity]
    let gallery: [String: StudioPaints]
    let passport: StudioPassport
    // Optional editor state for older archives. Keep this outside the
    // shareable activity and separate from any request or transaction.
    let offlinePlans: [String: String]

    init(activities: [StudioActivity], gallery: [String: StudioPaints], passport: StudioPassport,
         offlinePlans: [String: String]) {
        self.activities = activities
        self.gallery = gallery
        self.passport = passport.onDisk
        self.offlinePlans = offlinePlans
    }

    init(from decoder: Decoder) throws {
        let data = try decoder.container(keyedBy: CodingKeys.self)
        activities = try data.decode([StudioActivity].self, forKey:.activities)
        gallery = try data.decode([String: StudioPaints].self, forKey:.gallery)
        offlinePlans = (try? data.decode([String: String].self, forKey:.offlinePlans)) ?? [:]
        // A malformed optional island must not make the underlying shelf
        // unusable or silently turn memory back on.
        if data.contains(.passport) {
            passport = (try? data.decode(StudioPassport.self,forKey:.passport)) ?? StudioPassport(remembers:false)
        } else { passport = StudioPassport() }
    }
}

@MainActor final class StudioLibrary: ObservableObject {
    @Published private(set) var passport = StudioPassport()
    @Published private(set) var passportSaveFailed = false
    @Published private(set) var latestIsland: UUID?
    @Published private var guestPages: [String: StudioPassportPage] = [:]
    private var localSeats: [String:UUID] = [:]
    private var guestSeats: [String:UUID] = [:]
    private var awarded: [UUID] = []
    private var gallery: [String: StudioPaints] = [:]
    private var offlinePlans: [String: String] = [:]
    private var sharedPaints: [String: StudioPaints] = [:]
    @Published private(set) var parent: [StudioActivity] = []
    @Published private(set) var shared: [StudioActivity] = []
    @Published private(set) var needsLogin = false
    @Published private(set) var storageFailed = false
    @Published private(set) var syncFailed = false
    private(set) var context: StudioContext?
    private var requestID = UUID()
    private var authorSession = UUID()
    private let root: URL
    private let api: any StudioRemote

    init(root: URL? = nil, api: any StudioRemote = StudioAPI()) {
        self.root = root ?? StudioFiles.root
        self.api = api
    }

    private static func valid(_ activities: [StudioActivity], limit: Int) -> Bool {
        activities.count <= limit && Set(activities.map(\.id)).count == activities.count &&
            activities.allSatisfy(\.isValid)
    }

    func bind(_ next: StudioContext?) {
        if context == next {
            // Retrying protected local storage must not discard a current
            // therapist assignment, its progress, or an in-flight refresh.
            if storageFailed, let owner = next?.owner { loadShelf(owner) }
            return
        }
        requestID = UUID()
        authorSession = UUID()
        #if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
        portraitCache=nil
        #endif
        context = next
        gallery = [:]; sharedPaints = [:]; offlinePlans = [:]
        localSeats = [:]; guestSeats = [:]; guestPages = [:]; awarded = []
        passport = StudioPassport(); passportSaveFailed = false; latestIsland = nil
        parent = []; shared = []; needsLogin = false; syncFailed = false; storageFailed = false
        if let owner = next?.owner { loadShelf(owner) }
    }

    private func loadShelf(_ owner: StudioOwner) {
        let file = root.appendingPathComponent(owner.file)
        do {
            let data = try Data(contentsOf: file)
            let decoder = JSONDecoder()
            let archive = try? decoder.decode(StudioArchive.self, from: data)
            let activities = try archive?.activities ?? decoder.decode([StudioActivity].self, from: data)
            guard Self.valid(activities, limit: 16) else { throw StudioFailure.storage }
            localSeats = Dictionary(uniqueKeysWithValues: activities.map { ($0.id,UUID()) })
            parent = activities
            if let archive {
                passport = archive.passport.onDisk.keeping(Set(localSeats.keys))
                for item in activities {
                    if let colors = archive.gallery[item.id], validPaints(colors, for:item) { gallery[item.id] = colors }
                    if item.isOriginal, let design = archive.offlinePlans[item.id], design.utf8.count < 2048 {
                        offlinePlans[item.id] = design
                    }
                }
            }
        } catch CocoaError.fileReadNoSuchFile {
            // New profile. An unreadable or corrupt file instead blocks overwrite.
        } catch {
            storageFailed = true
            return
        }
        storageFailed = false
    }

    func refresh(_ scope: StudioContext) async {
        guard context == scope, let link = scope.connection else { return }
        let flight = UUID()
        requestID = flight
        do {
            let items = try await api.fetch(link)
            guard requestID == flight, context == scope, !Task.isCancelled else { return }
            guard Self.valid(items, limit: 8) else { throw StudioFailure.invalid }
            sharedPaints = sharedPaints.filter { id, _ in items.contains { $0.id == id && shared.contains($0) } }
            let retained = Set(items.filter(shared.contains).map(\.id))
            guestPages = guestPages.filter { retained.contains($0.key) }
            guestSeats = Dictionary(uniqueKeysWithValues: items.map { item in
                (item.id, retained.contains(item.id) ? guestSeats[item.id] ?? UUID() : UUID())
            })
            shared = items
            needsLogin = false; syncFailed = false
        } catch {
            guard requestID == flight, context == scope, !Task.isCancelled else { return }
            guestSeats = [:]; guestPages = [:]
            shared = []; sharedPaints = [:]
            needsLogin = error as? StudioFailure == .login
            syncFailed = !needsLogin
        }
    }

    func create(_ brief: StudioBrief, transaction: String, owner: StudioOwner) async throws -> StudioCreation {
        guard owner == context?.owner else { throw StudioFailure.changed }
        let session = authorSession
        let next = try await api.create(brief, transaction: transaction)
        try Task.checkCancellation()
        guard session == authorSession, owner == context?.owner else { throw StudioFailure.changed }
        return next
    }

    func createOriginal(_ original: StudioOriginalBrief, transaction: String, owner: StudioOwner) async throws -> StudioOriginalBuild {
        guard owner == context?.owner else { throw StudioFailure.changed }
        guard !storageFailed else { throw StudioFailure.storage }
        guard parent.count < 16 else { throw StudioFailure.full }
        guard let author = api as? any StudioOriginalRemote else { throw StudioOriginalFailure.disabled }
        try Task.checkCancellation()
        let session = authorSession
        let result = try await author.createOriginal(original,transaction:transaction)
        try Task.checkCancellation()
        guard session == authorSession, owner == context?.owner else { throw StudioFailure.changed }
        guard !parent.contains(where: { $0.id == result.activity.id }),
              !shared.contains(where: { $0.id == result.activity.id }) else { throw StudioFailure.invalid }
        return result
    }

    // Only return a candidate. The editor re-renders and validates it against
    // the complete saved activity before a revision may use it.
    func offlinePlan(for item: StudioActivity, owner: StudioOwner) -> String? {
        guard !storageFailed, context?.owner == owner, item.isOriginal, parent.contains(item),
              !shared.contains(where: { $0.id == item.id }) else { return nil }
        return offlinePlans[item.id]
    }

    func save(_ activity: StudioActivity, owner: StudioOwner, offlinePlan: String? = nil) throws {
        guard owner == context?.owner else { throw StudioFailure.changed }
        guard !storageFailed else { throw StudioFailure.storage }
        // Repeating the same save is safe. A revision needs a new identity,
        // or it would replace the original and discard its art and practice.
        guard activity.isValid,
              !shared.contains(where: { $0.id == activity.id }),
              !parent.contains(where: { $0.id == activity.id && $0 != activity }) else { throw StudioFailure.invalid }
        if let offlinePlan {
            guard activity.isOriginal, offlinePlan.utf8.count < 2048 else { throw StudioFailure.invalid }
        }
        let next = [activity] + parent.filter { $0.id != activity.id }
        guard next.count <= 16 else { throw StudioFailure.full }
        try persist(next, owner: owner, newPlan: offlinePlan.map { (activity.id, $0) })
    }

    func remove(_ id: String, owner: StudioOwner) throws {
        guard owner == context?.owner else { throw StudioFailure.changed }
        try persist(parent.filter { $0.id != id }, owner: owner)
    }

    func erase(_ owner: StudioOwner) throws {
        if owner == context?.owner { bind(nil) }
        try StudioFiles.erase(owner, in: root)
    }

    // Stored alongside this profile's private art. Erasing the profile removes
    // the whole folder. A memory reset retains drawings and creative work.
    private func journeyFile(_ owner: StudioOwner) -> URL {
        artDirectory(owner).appendingPathComponent("journey-v1.json")
    }

    func readJourney(owner: StudioOwner) throws -> Data? {
        guard context?.owner==owner, !storageFailed else {throw StudioFailure.changed}
        let file=journeyFile(owner)
        do {
            let handle=try FileHandle(forReadingFrom:file)
            defer {try? handle.close()}
            guard let bytes=try handle.read(upToCount:1_000_000),bytes.count<1_000_000 else {throw StudioFailure.storage}
            return bytes
        } catch CocoaError.fileReadNoSuchFile, CocoaError.fileNoSuchFile {return nil}
        catch {throw StudioFailure.storage}
    }

    #if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
    private struct JourneyPortraits:Decodable {
        struct Entry:Decodable {
            let activity:StudioActivity
            let casting:[String:String]
        }
        let png:Data?
        let episodes:[Entry]
    }
    private var portraitCache:(StudioOwner,JourneyPortraits?)?
    // Rendering only. Require an exact, saved parent-owned version, including
    // the alternate story branch. Revoked or assigned content never inherits art.
    func journeyCasting(_ item:StudioActivity,owner:StudioOwner,step:StudioStep)->(png:Data,actorID:String?)? {
        guard !storageFailed,context?.owner==owner,item.isOriginal,parent.contains(item),
              !shared.contains(where:{$0.id==item.id}),let script=step.script else {return nil}
        if portraitCache?.0 != owner {
            let document=(try? readJourney(owner:owner)).flatMap { try? JSONDecoder().decode(JourneyPortraits.self,from:$0) }
            portraitCache=(owner,document)
        }
        guard let doc=portraitCache?.1,let png=doc.png,png.count<=262144,
              let entry=doc.episodes.first(where:{$0.activity==item}),
              let i=(item.steps+(item.fork?.alternate ?? [])).firstIndex(of:step) else {return nil}
        if item.kind=="book" {return script.contains("put hero ") ? (png,"hero"):nil}
        return (png,entry.casting[String(i)])
    }
    #endif

    // Clear the progress fields even if this build does not include the
    // optional editor. An unreadable file must never be silently erased.
    private func forgetJourneyProgress(_ owner:StudioOwner) throws {
        guard let data=try readJourney(owner:owner) else {return}
        guard var object=try JSONSerialization.jsonObject(with:data) as? [String:Any],
              object["format"] as? Int==1,
              var chapters=object["episodes"] as? [[String:Any]] else {throw StudioFailure.storage}
        for index in chapters.indices {
            chapters[index]["cleared"]=0
            chapters[index]["endings"]=0
            chapters[index]["right"]=false
        }
        object["episodes"]=chapters
        let result=try JSONSerialization.data(withJSONObject:object,options:.withoutEscapingSlashes)
        guard result.count<1_000_000 else {throw StudioFailure.storage}
        try result.write(to:journeyFile(owner),options:[.atomic,.completeFileProtection])
    }

    func writeJourney(_ data:Data?,owner:StudioOwner) throws {
        guard context?.owner==owner,!storageFailed else {throw StudioFailure.changed}
        #if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
        portraitCache=nil
        #endif
        guard let data else {try removeIfPresent(journeyFile(owner));return}
        guard passport.remembers,data.count<1_000_000 else {throw StudioFailure.storage}
        try protectedDirectory(root)
        try protectedDirectory(artDirectory(owner))
        try data.write(to:journeyFile(owner),options:[.atomic,.completeFileProtection])
    }

    // Private illustrations use separate JPEG files to keep progression and
    // paint writes small. A random activity ID is never used as a path.
    private func artDirectory(_ owner: StudioOwner, _ itemID: String? = nil) -> URL {
        let folder = StudioFiles.art(owner, in: root)
        guard let itemID else { return folder }
        let key = SHA256.hash(data: Data(itemID.utf8)).map { String(format:"%02x",$0) }.joined()
        return folder.appendingPathComponent(key,isDirectory:true)
    }

    private func artFile(_ item: StudioActivity, owner: StudioOwner, page: Int) -> URL? {
        guard context?.owner == owner, parent.contains(item), !shared.contains(where: { $0.id == item.id }),
              item.steps.indices.contains(page) ||
                ((6...9).contains(page) && item.fork?.alternate.indices.contains(page - 6) == true)
        else { return nil }
        return artDirectory(owner,item.id).appendingPathComponent("\(page).jpg")
    }

    private static let artLimit = 256 * 1024
    private static func validArt(_ bytes: Data) -> Bool {
        guard (1...artLimit).contains(bytes.count),
              let source = CGImageSourceCreateWithData(bytes as CFData, nil),
              CGImageSourceGetType(source) as String? == "public.jpeg",
              CGImageSourceGetCount(source) == 1,
              let info = CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
              let width = info[kCGImagePropertyPixelWidth] as? Int,
              let height = info[kCGImagePropertyPixelHeight] as? Int,
              (1...2048).contains(width), (1...2048).contains(height),
              info[kCGImagePropertyGPSDictionary] == nil,
              CGImageSourceGetStatusAtIndex(source,0) == .statusComplete else { return false }
        return true
    }

    func privateArt(for item: StudioActivity, owner: StudioOwner, page: Int) -> Data? {
        guard let file = artFile(item,owner:owner,page:page),
              let size = try? file.resourceValues(forKeys:[.fileSizeKey]).fileSize, size <= Self.artLimit,
              let bytes = try? Data(contentsOf:file), Self.validArt(bytes) else { return nil }
        return bytes
    }

    func savePrivateArt(_ bytes: Data?, for item: StudioActivity, owner: StudioOwner, page: Int) throws {
        guard let file = artFile(item,owner:owner,page:page) else { throw StudioFailure.changed }
        guard !storageFailed else { throw StudioFailure.storage }
        if let bytes, !Self.validArt(bytes) { throw StudioFailure.invalid }
        do {
            if let bytes {
                try protectedDirectory(file.deletingLastPathComponent())
                try bytes.write(to:file, options:[.atomic,.completeFileProtection])
            } else {
                try removeIfPresent(file)
            }
            objectWillChange.send()
        } catch { throw StudioFailure.storage }
    }

    private func protectedDirectory(_ url: URL) throws {
        var folder = url
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        var attributes = URLResourceValues()
        attributes.isExcludedFromBackup = true
        try folder.setResourceValues(attributes)
    }

    private func removeIfPresent(_ url: URL) throws {
        try StudioFiles.removeIfPresent(url)
    }

    private func validPaints(_ colors: StudioPaints, for item: StudioActivity) -> Bool {
        guard item.kind == "game", item.route.contains("color") else { return false }
        let pictures = Set(item.route.indices.filter { item.route[$0] == "color" }.map { item.picture(at:$0) })
        return colors.allSatisfy { picture, paint in
            pictures.contains(picture) && paint.count <= 128 && paint.allSatisfy { key, ink in
                if key == "decal" { return item.decals.indices.contains(ink) }
                return (0...7).contains(ink) && !key.isEmpty && key.utf8.count <= 64 &&
                    key.range(of: "^[a-zA-Z0-9_-]+$", options: .regularExpression) != nil
            }
        }
    }

    func paints(for item: StudioActivity, owner: StudioOwner) -> StudioPaints {
        guard context?.owner == owner else { return [:] }
        if shared.contains(item) { return sharedPaints[item.id] ?? [:] }
        return parent.contains(item) ? gallery[item.id] ?? [:] : [:]
    }

    func savePaints(_ colors: StudioPaints, for item: StudioActivity, owner: StudioOwner) -> Bool {
        guard context?.owner == owner, validPaints(colors, for:item) else { return false }
        let clean = colors.filter { !$0.value.isEmpty }
        if shared.contains(item) { sharedPaints[item.id] = clean; return true }
        guard parent.contains(item) else { return false }
        var next = gallery
        next[item.id] = clean.isEmpty ? nil : clean
        do { try persist(parent, owner:owner, artwork:next); return true }
        catch { return false }
    }

    func seat(for item: StudioActivity, owner: StudioOwner) -> StudioPassportSeat? {
        guard context?.owner == owner else { return nil }
        if let id = guestSeats[item.id] {
            return shared.contains(item) ? StudioPassportSeat(activity:item, borrowed:true, id:id) : nil
        }
        guard let id = localSeats[item.id], parent.contains(item) else { return nil }
        return StudioPassportSeat(activity:item, borrowed:false, id:id)
    }

    func page(for seat: StudioPassportSeat) -> StudioPassportPage? {
        guard let owner = context?.owner, self.seat(for:seat.activity,owner:owner) == seat else { return nil }
        return (seat.borrowed ? guestPages : passport.pages)[seat.activity.id] ?? StudioPassportPage()
    }

    @discardableResult
    func chooseIsland(_ seat: StudioPassportSeat, earnedOnly: Bool = false) -> Bool {
        guard let page = page(for:seat), !earnedOnly || page.stars > 0 else { return false }
        if latestIsland != seat.id { latestIsland = seat.id }
        return true
    }

    // The host calls this only for a newly committed gameRep receipt.
    // One point per spoken turn, whether the profile asks for 1, 2 or 3
    // sayings. Recent gate tokens are a second guard, never serialized.
    @discardableResult
    func earned(gate: UUID, sequence: Int, for seat: StudioPassportSeat) -> Bool {
        guard sequence == 1, !awarded.contains(gate), var value = page(for:seat) else { return false }
        awarded.append(gate)
        if awarded.count > 64 { awarded.removeFirst() }
        value.earn()
        if latestIsland != seat.id { latestIsland = seat.id }
        return update(value, for:seat, practiced:true)
    }

    @discardableResult
    func decorate(_ change: StudioDecoration, for seat: StudioPassportSeat) -> Bool {
        if case .feature(let index) = change, !seat.activity.islandPictures.indices.contains(index) { return false }
        guard var value = page(for:seat), value.apply(change) else { return false }
        return update(value, for:seat)
    }

    @discardableResult
    func finishBonus(_ index: Int, for seat: StudioPassportSeat) -> Bool {
        guard var value = page(for:seat), value.finish(index) else { return false }
        return update(value,for:seat)
    }

    private func update(_ page: StudioPassportPage, for seat: StudioPassportSeat, practiced: Bool = false) -> Bool {
        guard let owner = context?.owner, page.isValid else { return false }
        let id = seat.activity.id
        if seat.borrowed {
            guestPages[id] = page
            return true
        }
        var next = passport
        next.pages[id] = page
        if practiced { next.recent = [id] + next.recent.filter { $0 != id } }
        guard next.remembers else { passport = next; return true }
        if passport == next && !passportSaveFailed { return true }
        do { try persist(parent,owner:owner,progress:next); return true }
        catch {
            // Keep earned decorations usable in this visit. Never throw into
            // the speech transaction or resubmit a rep to repair a display.
            passport = next
            passportSaveFailed = true
            return false
        }
    }

    func setPreferences(_ change: StudioPassportPreference, owner: StudioOwner) throws {
        guard owner == context?.owner else { throw StudioFailure.changed }
        var next = passport
        switch change {
        case .pin(let choices):
            guard passport.remembers, StudioPassport.accepts(choices) else { throw StudioFailure.invalid }
            next.pins = choices
        case .remember(let enabled):
            guard enabled != passport.remembers else { return }
            if enabled {
                // Preserve this visit's earned decorations only after the
                // grown-up explicitly opts back in. Guest pages stay local
                // to the visit and remain separate from this write.
                next.remembers = true
                try persist(parent,owner:owner,progress:next)
                return
            }
            try forgetJourneyProgress(owner)
            next = StudioPassport(remembers:false)
        case .forget:
            try forgetJourneyProgress(owner)
            next = StudioPassport(remembers:passport.remembers)
        }
        try persist(parent,owner:owner,progress:next)
        if case .pin = change { return }
        latestIsland = nil
        guestPages = [:]
    }

    private func persist(_ items: [StudioActivity], owner: StudioOwner,
                         artwork: [String: StudioPaints]? = nil, progress: StudioPassport? = nil,
                         newPlan: (String, String)? = nil) throws {
        guard !storageFailed else { throw StudioFailure.storage }
        do {
            try protectedDirectory(root)
            let previous = artwork ?? gallery
            let kept = Set(items.filter(parent.contains).map(\.id))
            let next = previous.filter { kept.contains($0.key) }
            let book = (progress ?? passport).keeping(kept)
            var plans = offlinePlans.filter { kept.contains($0.key) }
            if let newPlan { plans[newPlan.0] = newPlan.1 }
            let data = try JSONEncoder().encode(StudioArchive(activities: items, gallery: next, passport: book,
                                                              offlinePlans: plans))
            // Never acknowledge a removal while private art remains on disk.
            for item in parent where !kept.contains(item.id) {
                try removeIfPresent(artDirectory(owner,item.id))
            }
            try data.write(to: root.appendingPathComponent(owner.file), options: [.atomic, .completeFileProtection])
            gallery = next
            offlinePlans = plans
            if passport != book { passport = book }
            if passportSaveFailed { passportSaveFailed = false }
            if parent != items {
                localSeats = Dictionary(uniqueKeysWithValues: items.map { item in
                    (item.id, kept.contains(item.id) ? localSeats[item.id] ?? UUID() : UUID())
                })
                parent = items
            }
        } catch { throw StudioFailure.storage }
    }
}
#endif
