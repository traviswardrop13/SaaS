"""Run the actual Swift shelf model with and without the review supplement."""
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

root = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[1]
src = root / 'SonaNativePreview'
swift = (src / 'Sources/BookShelfView.swift').read_text()
models = swift[swift.index('private struct NativeBookCatalog:'):swift.index('private enum BookCalendar')]
test = """
import Foundation
private enum BookArtworkError: Error { case unavailable }
""" + models + """
private let catalog = try NativeBookCatalog.bundled.get()
private let originals = try JSONDecoder().decode(NativeBookCatalog.self, from: Data(contentsOf:
    Bundle.main.url(forResource: "Books", withExtension: "json")!))
private let originalIDs = Set(originals.books.map(\\.id))
if CommandLine.arguments.last == "base" {
    precondition(catalog.books.map(\\.id) == originals.books.map(\\.id))
    precondition(catalog.books.allSatisfy { $0.position == nil })
} else {
    precondition(catalog.books.count > originals.books.count)
    precondition(catalog.books.first { $0.id == "painted-theo" }!.position == nil)
    precondition(catalog.containsLegacyTitle("rory-rainbow"))
    for sound in Set(originals.books.map(\\.sound)) {
        for pos in BookPosition.allCases {
            let matches = catalog.filtered(sound: sound, position: pos, day: "2026-12-21")
            precondition(matches.count >= 2, sound + pos.rawValue)
            precondition(matches.allSatisfy { $0.position == pos && $0.sound == sound && $0.season == nil })
        }
    }
    precondition(!catalog.filtered(sound: "", position: nil, day: "2026-12-21").contains { $0.season != nil })
    precondition(catalog.filtered(sound: "S", position: .initial, day: "2026-10-27").contains { $0.id == "sid-halloween" })
    for book in catalog.books where !originalIDs.contains(book.id) {
        precondition(!catalog.containsLegacyTitle(book.id) && book.pages.count == 8)
        precondition(book.pages.allSatisfy { !$0.art.isEmpty && !$0.alt.isEmpty && $0.key != nil })
        precondition(book.pages.contains { $0.art == book.cover && $0.alt == book.coverAlt })
    }
}
print("Shelf OK", catalog.books.count, "books")
"""
with tempfile.TemporaryDirectory() as d:
    folder = Path(d)
    (folder / 'main.swift').write_text(test)
    shutil.copy(src / 'Content/Books.json', folder)
    compiler = ['swiftc', '-module-cache-path', str(folder / 'cache'), str(folder / 'main.swift'),
                '-o', str(folder / 'check')]
    subprocess.run(compiler + ['-D', 'SONA_POSITION_BOOKS'], check=True)
    subprocess.run([str(folder / 'check'), 'base'], check=True)
    (folder / 'PositionBooks.json').write_text('{"version":1,"initialIDs":[],"descriptions":{},"books":[]}')
    subprocess.run([str(folder / 'check'), 'base'], check=True)
    shutil.copy(src / 'Content/PositionBooks.json', folder)
    subprocess.run([str(folder / 'check'), 'preview'], check=True)
    # Even with a mistakenly copied supplement a standard distribution build stays on the approved shelf.
    subprocess.run(compiler, check=True)
    subprocess.run([str(folder / 'check'), 'base'], check=True)
