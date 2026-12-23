import Foundation
import SonaSpeechCore

/// Authored lines from game and reader plans only.
/// No microphone data or transcripts reach this service.
@MainActor final class GameSpeechNarration: GameSpeechPromptProviding {
    enum Failure: Error { case unavailable, invalidAudio, invalidPlan }
    private let session: URLSession
    private var cache: [String: Data] = [:]
    // Only the current request, the upcoming caption, and one line still
    // finishing after a quick turn can be in flight in this reader.
    private var pending: [String: (id: UUID, fetch: Task<Data, Error>)] = [:]
    // If a speculative request already failed, use local speech immediately
    // on that page. A replay is always allowed to retry the selected voice.
    private var failedUntil: [String: TimeInterval] = [:]
    private var askedForGo = false
    private var go: Data?

    init(session: URLSession? = nil) {
        if let session { self.session = session }
        else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.urlCache = nil; configuration.httpCookieStorage = nil
            self.session = URLSession(configuration: configuration)
        }
    }

    func prepare(plan: GameSpeechGatePlan, includeIntro: Bool) async throws -> [PracticePrompt] {
        guard plan.isSupported else { throw Failure.invalidPlan }
        guard plan.voiceOn && plan.volume != 0 else { return [] }
        async let pendingGo = optionalGo(voice: plan.voiceID)
        var result: [PracticePrompt] = []
        if includeIntro, let intro = plan.intro, !intro.isEmpty {
            result.append(try await prompt(intro, plan: plan))
        }
        result.append(try await prompt("Say... " + plan.word + ".", plan: plan))
        if let bytes = await pendingGo {
            result.append(.init(text: "Go!", encodedAudio: try GuidedPracticePCM.wave(bytes), volume: plan.volume))
        }
        try Task.checkCancellation()
        return result
    }

    /// Fixed authored content only. The caller supplies a source page line,
    /// never a child's name, transcript, recording, or generated feedback.
    func authoredPrompt(_ text: String, voice: String, volume: Float, timeout: TimeInterval = 8) async throws -> PracticePrompt {
        guard !text.isEmpty, text.utf16.count <= 1_000 else { throw Failure.invalidPlan }
        do {
            let bytes = try await narration(text, voice: voice, timeout: timeout)
            return .init(text: text, encodedAudio: try GuidedPracticePCM.wave(bytes), volume: volume)
        } catch is CancellationError { throw CancellationError() }
        catch {
            try Task.checkCancellation()
            return .init(text: text, systemSpeech: .init(text: text), volume: volume)
        }
    }

    /// At most the first lookup waits for Go. A missing clip never falls back
    /// to a synthesized replacement or a new network wait every turn.
    func goPrompt(voice: String, volume: Float) async -> PracticePrompt? {
        guard let bytes = await optionalGo(voice: voice), let wave = try? GuidedPracticePCM.wave(bytes) else { return nil }
        return .init(text: "Go!", encodedAudio: wave, volume: volume)
    }

    private func prompt(_ text: String, plan: GameSpeechGatePlan) async throws -> PracticePrompt {
        try await authoredPrompt(text, voice: plan.voiceID, volume: plan.volume)
    }

    /// Authored text only. No playback, microphone, or scoring.
    func preload(_ text: String, voice: String) {
        guard !text.isEmpty, text.utf16.count <= 1_000 else { return }
        let key = voice + "|" + text
        let now = ProcessInfo.processInfo.systemUptime
        failedUntil = failedUntil.filter { $0.value > now }
        guard pending.count < 3, cache[key] == nil, pending[key] == nil, failedUntil[key] == nil else { return }
        let id = UUID()
        let fetch = Task { @MainActor [weak self] () throws -> Data in
            guard let self else { throw CancellationError() }
            defer { if self.pending[key]?.id == id { self.pending[key] = nil } }
            try Task.checkCancellation()
            do {
                return try await self.fetch(text, voice: voice, timeout: 2.4)
            } catch {
                if !Task.isCancelled && self.pending[key]?.id == id {
                    self.failedUntil[key] = ProcessInfo.processInfo.systemUptime + 30
                }
                throw error
            }
        }
        pending[key] = (id, fetch)
    }

    func cancelPreloads() {
        for item in pending.values { item.fetch.cancel() }
        pending.removeAll()
        failedUntil.removeAll()
    }

    private func narration(_ text: String, voice: String, timeout: TimeInterval = 8) async throws -> Data {
        let key = voice + "|" + text
        if let cached = cache[key] { return cached }
        if let task = pending[key]?.fetch {
            // This caller already receives the error from the running task.
            defer { failedUntil[key] = nil }
            let result = try await task.value
            try Task.checkCancellation()
            return result
        }
        if let deadline = failedUntil.removeValue(forKey: key),
           deadline > ProcessInfo.processInfo.systemUptime { throw Failure.unavailable }
        return try await fetch(text, voice: voice, timeout: timeout)
    }

    private func fetch(_ text: String, voice: String, timeout: TimeInterval) async throws -> Data {
        let key = voice + "|" + text
        var request = URLRequest(url: URL(string: "https://app.speaksona.com/api/tts")!)
        request.httpMethod = "POST"; request.timeoutInterval = timeout
        request.httpShouldHandleCookies = false
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("https://app.speaksona.com", forHTTPHeaderField: "Origin")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["text": text, "voice": voice, "stable": true])
        let (bytes, response) = try await session.data(for: request, delegate: GameSpeechRedirectGuard())
        guard let response = response as? HTTPURLResponse, response.statusCode == 200,
              response.url?.scheme == "https", response.url?.host == "app.speaksona.com" else { throw Failure.unavailable }
        guard !bytes.isEmpty, bytes.count.isMultiple(of: 2), bytes.count <= 2_000_000 else { throw Failure.invalidAudio }
        if response.value(forHTTPHeaderField: "X-Sona-Voice-Keep") != "0" {
            if cache.count >= 64 { cache.removeAll(keepingCapacity: true) }
            cache[key] = bytes
        }
        return bytes
    }

    private func optionalGo(voice: String) async -> Data? {
        if let go { return go }
        guard !askedForGo else { return nil }
        askedForGo = true
        go = try? await narration("Go!", voice: voice, timeout: 1.5)
        return go
    }
}

private final class GameSpeechRedirectGuard: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}
