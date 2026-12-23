import Foundation
import CryptoKit
import ImageIO

// Run with "swift tests/CheckBookCatalog.swift [project directory or compiled .app]".
struct BookPage: Decodable {
    let text, art, alt: String
    let key: String?
}

struct CatalogBook: Decodable {
    let id, title, sound, cover, coverAlt: String
    let pages: [BookPage]
}

struct Catalog: Decodable {
    let books: [CatalogBook]
}

struct CheckFailure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

// Fingerprints of Rachel’s approved (sound, title, eight ordered page-text/word pairs).
// Other titles, future art revisions and unrelated metadata may change independently.
let approved = [
    "runaway-ribbon": "87482d449a3af5c961703a35f86467939aba02e6d3d57dce658bf63ac9dd3890",
    "robot-sleepy-giant": "a779f70d700f25bf6f125d4b12a291af5ff72f2c3aaf6b36fe7e5ed6c7aee5fb",
    "where-did-the-seed-go": "8a13f29be20fa052fe2168cde480679c8a0b76871d2988f77b6bdc6bb4fbcfb5",
    "show-behind-the-sofa": "1cf5688ffaa9e5dd09aaa8f617b0bcc507e09e970da3b75f0290b1a5527e6e68",
    "ladybug-ferry": "37929d67f1535feda8c4264819ddc54c8893dd3f8e34a52026709fddc4807b22",
    "ladder-for-the-moon": "dba2f3b00946c4a21355b7f9aee34a1e7d0a0b5360269a5dad5dbbc4ab70bf5f"
]

func checkIllustration(_ path: String, description: String, expected: String, artRoot: URL) throws {
    guard path == "/assets/books/" + expected, !description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        throw CheckFailure("Invalid illustration path or missing description: " + expected)
    }
    let file = artRoot.appendingPathComponent(expected)
    let data = try Data(contentsOf: file)
    guard data.count <= 12 * 1024 * 1024, data.count >= 12,
          data.starts(with: Data("RIFF".utf8)), data[8..<12] == Data("WEBP".utf8),
          let source = CGImageSourceCreateWithData(data as CFData, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary),
          image.width > 0, image.height > 0 else {
        throw CheckFailure("Reader cannot decode " + path)
    }
}

func checkBooks(at root: URL) throws {
    let source = root.appendingPathComponent("SonaNativePreview/Content/Books.json")
    let bundled = root.appendingPathComponent("Content/Books.json")
    let catalog: URL, art: URL
    if FileManager.default.fileExists(atPath: source.path) {
        catalog = source
        art = root.appendingPathComponent("Artwork/books")
    } else {
        catalog = FileManager.default.fileExists(atPath: bundled.path) ? bundled : root.appendingPathComponent("Books.json")
        art = root.appendingPathComponent("books")
    }
    let data = try Data(contentsOf: catalog)
    let books = try JSONDecoder().decode(Catalog.self, from: data).books
    let ids = Set(books.map(\.id))
    guard ids.count == books.count, Set(approved.keys).isSubset(of: ids) else {
        throw CheckFailure("Duplicate or missing book ID, including approved titles")
    }
    for book in books {
        let id = book.id
        guard let expected = approved[id] else { continue }
        let text = [book.sound, book.title] + book.pages.flatMap { [$0.text, $0.key ?? ""] }
        let fingerprint = SHA256.hash(data: Data(text.joined(separator: "\u{0}").utf8)).map { String(format: "%02x", $0) }.joined()
        guard fingerprint == expected, book.pages.count == 8 else { throw CheckFailure("Manuscript changed: " + id) }
        try checkIllustration(book.cover, description: book.coverAlt, expected: id + "/cover.webp", artRoot: art)
        for (index, page) in book.pages.enumerated() {
            let filename = String(format: "/p%02d.webp", index + 1)
            try checkIllustration(page.art, description: page.alt, expected: id + filename, artRoot: art)
        }
    }
}

do {
    let root = CommandLine.arguments.dropFirst().first.map { URL(fileURLWithPath: $0) }
        ?? URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    try checkBooks(at: root)
    print("Verified six approved manuscripts, 48 exact page/word pairs and all 54 decoded book illustrations.")
} catch {
    FileHandle.standardError.write(Data(("Book QA: " + String(describing: error) + "\n").utf8))
    exit(1)
}
