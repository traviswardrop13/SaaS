# Build 20 word position books

Open [PositionBooks.html](PositionBooks.html) from this folder. It reads the existing illustrations from the adjacent Artwork folder. Choose a sound and position, then expand a story to see each picture, narration line and highlighted prompt. The opening selection shows S. The review runs locally.

## Proposed changes for Rachel to review

- Check the new words, sentences, pictures and highlighted letters in all 85 drafts. Each prompt targets a sound in one word position. The surrounding story can contain that sound elsewhere. For example, “face” ends in the S sound even though the word ends in the letter E.
- Check the 60 existing titles classified by their beginning practice words, including seasonal books. The mixed book with “bath” and “Theo” stays in All. Original manuscripts, artwork, page order and reading history are unchanged.
- Check the separate voiced and voiceless TH sets and the ending R words. Each eligible page uses the existing two repetitions. A child can still listen or read without a speech turn.
- Review the homework exception to the book age check. The bookshelf asks for a word at every age (`anyAge`, since 1.0.20), so the age check and this exception only apply to a request that does not set it. There, a younger child gets a spoken turn in a Beginning, Middle or End book when active homework names that sound. A specific position or word list narrows the exception to matching pages. `tests/position-books.cjs` checks it at age four with S in the middle of a word: “messy” is asked only during the assignment. Book turns still count as play.
- Check the shelf default and assignment behavior. Beginning, Middle and End apply within the current sound. A saved position sets the initial filter. A matching homework position takes precedence. Tapping a shelf filter does not change a child’s saved settings. Mixed, vocalic R and blends have no dedicated shelf filter.

The 85 eight-page drafts add 9 beginning, 38 middle and 38 ending books. The same illustrated sequence can tell different stories across sounds. Each sound has distinct source illustrations across its new and existing titles.

## Preview and checks

Debug builds include the review shelf. A standard release excludes PositionBooks.json and ignores it even if it is accidentally copied. For a local build 20 review using the Release configuration, use an empty SONA_BOOK_DRAFTS build setting and append SONA_POSITION_BOOKS to the existing Swift compilation conditions. Preserve the Studio conditions. Keep the standard release settings until the content and behavior are approved.

Run these checks from native/family-ios after changing a draft. The uppercase letters in tests/Fixtures/position-words.json represent the intended written emphasis, grouped by target sound and position. Check a new pronunciation independently before adding it.

```sh
node tests/position-books.cjs
python3 tests/check-position-shelf.py
python3 tests/check-book-history.py
python3 tests/reader-lookahead.py
python3 tests/check-studio-catalog-routing.py
swift tests/CheckBookCatalog.swift
python3 Review/build-position-review.py
```

On an iPhone, open Books with S selected. Try Two Dabs of Paint under Middle and A Race to the Moon under End. Listen to the narration, check the two requested repetitions and try read-only mode. Check that the bookmark stays with the story across filter changes and that switching children restores the right shelf. Confirm Premium locks, a homework position and the unfiltered shelf.
