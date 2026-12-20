// Synthetic sign-ins only. A clinician's personal credentials belong to the
// current presentation and must never become an Add a family invitation.
import assert from "node:assert/strict";
import { readFileSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { execFileSync } from "node:child_process";
import { tmpdir } from "node:os";
import { join } from "node:path";

const source = name => readFileSync(new URL("../native/slp-swift/SonaSLP/" + name + ".swift", import.meta.url), "utf8");
assert.match(source("App/SonaSLPApp"), /\.sheet\(item: \$model\.personalLogin\)/, "one sheet covers both Welcome and the main tabs");
for (const screen of ["SettingsView", "SignInView"]) assert.match(source("Views/" + screen), /MyAppLoginButton\(\)/);
const sheet = source("Views/PersonalLoginView"), model = source("App/AppModel"), login = source("App/PersonalLogin");
for (const text of ["Your app login", "My app login", "Username", "Password", "Download Sona", "No thanks — just use Sona",
                    "https://apps.apple.com/us/app/sona-speech/id6785755867", "Get a new password", "Sign in again"]) {
  assert.ok(sheet.includes(text), text);
}
assert.match(sheet, /\.task\s*\{\s*await login\.load\(in: model\)/, "load on presentation");
assert.match(sheet, /\.confirmationDialog\([\s\S]*?role: \.destructive[\s\S]*?reset: true/, "confirm before replacing");
assert.equal((sheet.match(/reset: true/g) || []).length, 1);
assert.match(sheet, /\.localOnly: true/);
assert.match(sheet, /\.expirationDate:/);
assert.doesNotMatch(sheet + login, /UserDefaults|AppStorage|SceneStorage|Keychain|print\(|URLQueryItem|api\/slp\/family/);
assert.match(source("API/API"), /forHTTPHeaderField: "Origin"/);
assert.match(source("API/Models"), /decodeNil\(forKey: \.appLogin\)/);
console.log("PASS personal login appears from Welcome and Settings with explicit reset confirmation");

if (process.platform === "darwin") {
  const dir = mkdtempSync(join(tmpdir(), "sona-slp-login-"));
  try {
    // Leave SwiftUI observation instrumentation to the iOS build. The
    // standalone runner exercises the Foundation models and real URLRequests.
    const swift = ["API/API", "API/Models", "API/Derive"].map(source).concat(model, login).join("\n")
      .replace(/^@Observable$/gm, "");
    const file = join(dir, "PersonalChecks.swift"), run = join(dir, "PersonalChecks");
    writeFileSync(file, swift + String.raw`

let email = "clinician@sona.invalid", user = "slpotter4728"
final class Fixture: URLProtocol {
    static var account: [String:Any] = ["ok":true, "email":email, "code":""]
    static var reply: [String:Any] = ["ok":true, "user":user, "password":"demo2345"]
    static var status = 200
    static var posts: [[String:String]] = []
    static var hold = false
    static let sent = DispatchSemaphore(value: 0), resume = DispatchSemaphore(value: 0)
    static func hasStarted() -> Bool { sent.wait(timeout:.now()) == .success }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let url = request.url!, path = url.path
        precondition(url.host == "app.speaksona.com" && url.scheme == "https" && url.query == nil)
        var answer: [String:Any] = ["ok":true], status = 200
        switch path {
        case "/api/slp/auth/me": answer = Self.account
        case "/api/slp", "/api/slp/auth/logout": break
        case "/api/slp/personal-login":
            precondition(request.httpMethod == "POST")
            precondition(request.value(forHTTPHeaderField: "Origin") == "https://app.speaksona.com")
            precondition(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
            precondition(request.value(forHTTPHeaderField: "Cache-Control") == "no-store")
            var data = request.httpBody ?? Data()
            if let stream = request.httpBodyStream {
                stream.open(); defer { stream.close() }
                var bytes = [UInt8](repeating:0, count:2048)
                let count = stream.read(&bytes, maxLength:bytes.count)
                if count > 0 { data.append(contentsOf: bytes.prefix(count)) }
            }
            Self.posts.append(try! JSONSerialization.jsonObject(with:data) as! [String:String])
            answer = Self.reply; status = Self.status
            if Self.hold {
                Self.sent.signal()
                precondition(Self.resume.wait(timeout:.now()+5) == .success)
            }
        default: fatalError("unrelated route")
        }
        if path != "/api/slp/personal-login" { precondition(request.value(forHTTPHeaderField:"Origin") == nil) }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url:url, statusCode:status, httpVersion:nil, headerFields:nil)!, cacheStoragePolicy:.notAllowed)
        client?.urlProtocol(self, didLoad:try! JSONSerialization.data(withJSONObject:answer))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
@main struct Checks {
    @MainActor static func main() async {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [Fixture.self]
        config.httpCookieStorage = nil
        let model = AppModel(api: API(session: URLSession(configuration: config)))
        for field in [nil, "", 123] as [Any?] {
            Fixture.account["appLogin"] = field
            await model.start()
            model.openPersonalLogin()
            precondition(model.personalLogin == nil)
        }
        Fixture.account["appLogin"] = NSNull()
        Fixture.account["ok"] = false
        await model.start()
        model.openPersonalLogin()
        precondition(model.phase == .signedOut && model.personalLogin == nil && Fixture.posts.isEmpty)
        Fixture.account["ok"] = true
        await model.start()
        precondition(model.phase == .needsProfile)
        let first = model.personalLogin!
        await first.load(in: model)
        precondition(first.user == user && first.password == "demo2345")
        await first.load(in: model)
        precondition(Fixture.posts == [["action":"ensure", "email":email]])
        model.personalLogin = nil
        precondition(first.password == nil)
        model.openPersonalLogin()
        let reopened = model.personalLogin!
        await reopened.load(in: model)
        precondition(reopened.user == user && reopened.password == nil && Fixture.posts.count == 1)
        Fixture.account["code"] = "clinic"
        Fixture.account["appLogin"] = user
        await model.start()
        precondition(model.phase == .ready && model.personalLogin == nil)
        model.openPersonalLogin()
        let known = model.personalLogin!
        Fixture.reply["password"] = "demo6789"
        await known.load(in: model, reset: true)
        precondition(known.password == "demo6789" && Fixture.posts.count == 2)
        precondition(Fixture.posts.last == ["action":"reset", "email":email, "user":user])
        model.me?.email = "other@sona.invalid"
        precondition(model.personalLogin == nil && known.password == nil)
        Fixture.account["appLogin"] = NSNull()
        await model.start()
        let pending = model.personalLogin!
        Fixture.hold = true
        let task = Task { await pending.load(in: model) }
        while !Fixture.hasStarted() { await Task.yield() }
        model.personalLogin = nil
        model.openPersonalLogin()
        Fixture.resume.signal()
        await task.value
        Fixture.hold = false
        precondition(pending.password == nil && model.personalLogin?.password == nil)
        Fixture.reply["password"] = nil
        let race = model.personalLogin!
        await race.load(in: model)
        precondition(race.user == user && race.password == nil)
        Fixture.reply = ["ok":true, "user":"slpother2727", "password":"never"]
        await race.load(in: model, reset:true)
        precondition(race.password == nil && race.error != nil)
        for code in [401, 409, 503] {
            await model.start()
            let sheet = model.personalLogin!
            Fixture.status = code
            Fixture.reply = ["ok":false, "error":"private details"]
            await sheet.load(in: model)
            precondition(sheet.password == nil && sheet.error != nil && sheet.error != "private details")
            precondition(sheet.needsSignIn == (code != 503))
        }
        Fixture.status = 200
        Fixture.reply = ["ok":true, "user":user, "password":"demo2345"]
        let retry = model.personalLogin!
        await retry.load(in: model)
        precondition(retry.password == "demo2345" && retry.error == nil)
        model.me?.appLogin = .issued("changed2222")
        precondition(retry.password == nil && model.personalLogin == nil)
        await model.start()
        let expiring = model.personalLogin!
        await expiring.load(in: model)
        precondition(expiring.password != nil)
        model.phase = .signedOut
        precondition(expiring.password == nil && model.personalLogin == nil && model.me == nil)
        await model.start()
        let logout = model.personalLogin!
        await logout.load(in: model)
        precondition(logout.password != nil)
        await model.signOut()
        precondition(logout.password == nil && model.personalLogin == nil && model.me == nil)
        print("PASS Swift native verification, personal login, request headers, reset, stale replies and sign-out")
    }
}
`);
    execFileSync("xcrun", ["swiftc", "-swift-version", "5", "-parse-as-library", "-module-cache-path", join(dir, "cache"), file, "-o", run],
      { stdio: "inherit", timeout: 90000 });
    execFileSync(run, [], { stdio: "inherit", timeout: 15000 });
  } finally { rmSync(dir, { recursive: true, force: true }); }
}
