#!/usr/bin/env python3
"""Exercise the actual shelf completion expression against migrated and per-title history."""
from pathlib import Path
import subprocess
import sys
import tempfile


PROJECT = Path(__file__).resolve().parents[1]
SOURCE = PROJECT / "SonaNativePreview/Sources/BookShelfView.swift"
MODELS = PROJECT / "SonaNativePreview/Sources/BookCatalog.swift"
CATALOG = PROJECT / "SonaNativePreview/Content/Books.json"

HARNESS = """
import Foundation
private enum BookArtworkError: Error { case unavailable }
private struct BookBookmark { let finished: Bool }

private func checked(_ book: NativeBook, _ catalog: NativeBookCatalog?,
                     _ bookmarks: [String: BookBookmark] = [:], _ readTitles: [String] = [],
                     _ oldReadSounds: [String] = []) -> Bool {
FINISHED_EXPRESSION
    return finished
}

MODELS

private let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
private let catalog = try JSONDecoder().decode(NativeBookCatalog.self, from: data)
private let nativeTitles = Set(["runaway-ribbon", "robot-sleepy-giant", "where-did-the-seed-go",
                                "show-behind-the-sofa", "ladybug-ferry", "ladder-for-the-moon"])
private func require(_ value: Bool, _ context: String) {
    if !value { print("Book history failed: " + context); exit(1) }
}
require(nativeTitles.isSubset(of: Set(catalog.books.map { $0.id })), "missing expected title")
for book in catalog.books where nativeTitles.contains(book.id) || book.id == "rory-rainbow" {
    require(!checked(book, catalog), book.id + " initially unread")
    require(!checked(book, catalog, [book.id: BookBookmark(finished: false)]), book.id + " unfinished")
    require(checked(book, catalog, [book.id: BookBookmark(finished: true)]), book.id + " saved completion")
    require(checked(book, catalog, [:], [book.title]), book.id + " migrated title")
    let migrated = checked(book, catalog, [:], [], [book.sound.uppercased()])
    require(migrated == !nativeTitles.contains(book.id), book.id + " migrated sound")
}
require(catalog.books.contains { $0.id == "rory-rainbow" }, "missing legacy comparison title")
print("Verified seven old and new titles across five reading-history cases each.")
"""


def main():
    source = Path(sys.argv[1]).read_text() if len(sys.argv) > 1 else SOURCE.read_text()
    catalog = Path(sys.argv[2]) if len(sys.argv) > 2 else CATALOG
    card = source.index("    private func bookCard(")
    start = source.index("        let finished =", card)
    end = source.index("        return Button {", start)
    models = MODELS.read_text()
    models = models[models.index("struct NativeBookCatalog:"):models.index("enum BookCalendar")]
    test = HARNESS.replace("FINISHED_EXPRESSION", source[start:end]).replace("MODELS", models)
    with tempfile.TemporaryDirectory(prefix="sona-book-history-") as folder:
        folder = Path(folder)
        mainfile = folder / "main.swift"
        runner = folder / "check-books"
        mainfile.write_text(test)
        subprocess.run(["swiftc", "-module-cache-path", str(folder / "module-cache"),
                        str(mainfile), "-o", str(runner)], check=True)
        return subprocess.run([str(runner), str(catalog)]).returncode


if __name__ == "__main__":
    sys.exit(main())
