import Foundation

/// A standalone release carries the exact web source its migrations were checked against.
/// In the monorepo, the same tests can read the application's canonical public folder.
func legacyWebSource() throws -> String {
    var project = URL(fileURLWithPath: #filePath)
    for _ in 0..<5 { project.deleteLastPathComponent() }
    let captured = project.appendingPathComponent("Baseline/public/sona.js")
    if FileManager.default.fileExists(atPath: captured.path) {
        return try String(contentsOf: captured, encoding: .utf8)
    }
    let repository = project.deletingLastPathComponent().deletingLastPathComponent()
    return try String(contentsOf: repository.appendingPathComponent("public/sona.js"), encoding: .utf8)
}
