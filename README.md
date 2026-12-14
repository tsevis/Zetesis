# Zetesis

<img src="documents/icon.png" width="128" align="right" alt="Zetesis' icon: a black-figure Greek capital Zeta on terracotta, over a meander band.">

A native macOS app that searches inside every book of a large personal library: PDF (scanned
ones too), EPUB, DjVu, Word, RTF, OpenDocument, plain text and folders of Markdown with images. Any
folder of books works, Calibre libraries included, and nothing in it is moved or written to. Named after *zetesis* (ζήτησις), the ancient
philosophers' word for inquiry: the search that goes on until it finds.

**Version 0.6.0.** SwiftUI, macOS 15 or later. The interface is in English, Greek, Italian, German,
French and Ukrainian, following the system's language.

![Searching for "acanthus": 110 books with matches, each with the pages and passages where the word appears, and the chosen book's matching pages on the right.](documents/screenshots/search.png)

<table>
  <tr>
    <td width="60%"><img src="documents/screenshots/reader.png" alt="The reader, opened at a matching page with the word highlighted and every other matching page listed beside it."></td>
    <td width="40%"><img src="documents/screenshots/settings.png" alt="Settings: the library folder, its size and last update, background updates and topic folders."></td>
  </tr>
</table>

## What it does

- **Full-text search over every page.** Results arrive while you type. Each one names the pages
  where the words appear and shows the passages around them. `"two words"` searches a phrase,
  `geom*` a prefix, `OR` gives alternatives and `-word` excludes a word. Accents and case are ignored.
- **Search by meaning.** Switched on in Settings, it finds pages about what you describe even when
  they use other words, or another language: a Greek question finds English pages. Every page is read
  once by the [bge-m3](https://huggingface.co/BAAI/bge-m3) model through llama.cpp, in the background,
  newest books first; for a large library this takes hours, and each book can be searched by meaning
  as soon as it is done. The ✨ magnifier in the toolbar adds meaning to the search by words: the two
  rankings are merged (reciprocal rank fusion), so books with the exact words keep their highlighted
  passages and books found only by meaning list their “Nearest Pages by Meaning”, in the book
  view and in the reader. Only pages close to the question count, so a book unrelated to it stays
  out of the results. It needs `brew install llama.cpp` and the model,
  `hf download ggml-org/bge-m3-Q8_0-GGUF bge-m3-q8_0.gguf`; nothing is downloaded by the app.
- **A reader that opens at the page.** It opens the PDF at the page that matched, with the words
  highlighted, and lists every other matching page beside it. Books without a PDF show the indexed
  text of the page instead.
- **Titles from the books.** A file named `Title (Author)` is read as such. Otherwise the title and
  author come from the book itself: Calibre's `metadata.opf`, the EPUB's package or the PDF's info.
- **Topics.** The sidebar groups books by topic. A new book takes the topic of the other books in its
  folder; otherwise the folder's name when it holds several books; otherwise its first metadata
  subject; otherwise the topic of the books it resembles. Automatic topics are marked ✨ until you
  confirm or change them. The **+** beside Topics makes a new, empty topic. To file books, drag
  them from the list onto a topic in the sidebar (⌘- or ⇧-click selects several), or use a book's topic
  menu. On request, a `_Topics/` folder in the library holds the same grouping as
  symlinks. Nothing is moved.
- **Scanned books.** PDFs whose pages are mostly images are read with macOS's text recognition, in
  the background after the normal update, the ones with the least text first. A book becomes
  searchable as soon as it is done. Vision reads Latin and Cyrillic scripts, Chinese, Japanese,
  Korean, Arabic and others, but not Greek. For Greek, monotonic and polytonic, install Tesseract
  (`brew install tesseract tesseract-lang`): pages Vision is unsure of and that Tesseract sees as
  Greek are read by Tesseract, and so is every page of a book with a Greek title. Without it, books
  with Greek titles wait for it instead of getting garbled text.
- **Export.** Every book that matches a search can be saved as one Markdown file, with its best
  passages and `file://` links to the exact PDF pages.
- **Always current.** While the app is open, a book copied into the library is indexed once the copy
  has finished. A LaunchAgent, switched on in Settings, does the same while the app is closed. Only
  new or changed books are processed.
- **Works without the disk.** The index lives on the internal disk, so search still works when the
  library's external drive is unplugged. Opening files needs the drive.

## How it is built

- `Engine/` (Python 3.10+, standard library only). It scans the library, extracts text per page
  (`pdftotext` and `pdfinfo` from poppler, `djvutxt` from djvulibre for DjVu, macOS's `textutil` for
  Word, RTF and OpenDocument), classifies new books and keeps the SQLite FTS5 index up to date.
  The app copies it into `~/Library/Application Support/Zetesis/Engine` and runs it there.
- `Zetesis/` (Swift). It reads the index directly through the system SQLite. Its strings are in
  `Zetesis/Resources/Localizable.xcstrings`.
- `OCRTool/` (Swift, PDFKit and Vision). `zetesis-ocr`, embedded in `Contents/MacOS`, recognises the
  pages of a PDF that have no text of their own, handing Greek pages to Tesseract when it is
  installed; the engine runs it one book at a time.
- Search by meaning. The engine (`embed.py`) runs `llama-server` with bge-m3 and stores one vector per
  page in the index (int8 with a scale, about 1 KB a page), keeping them across full rebuilds for
  books whose text did not change. The app embeds the query with its own `llama-server`, stopped
  after ten idle minutes, and compares it with every page vector in memory (Accelerate). A page is
  kept when its cosine similarity is at least 0.45 and within 0.12 of the best page's
  (`VectorSearch.relevant`); both limits were set on a labelled sample of the library.
- **Design for large libraries.**
  - A page's rowid encodes its book (`book << 17 | n`). Ranking books therefore only reads the FTS
    doclist and never looks a page up.
  - Books are scored by a book-level BM25 over their matching pages.
  - Snippets are fetched only for the result rows on screen.
  - Page text is stored deflate-compressed.
  - The inventory re-lists only the folders whose modification time changed.
  - A full rebuild writes a new index file and moves a pointer, so the app never reads a file that is
    being replaced.

Working data (the inventory, `topics.json`, `metadata.json` and the text cache) and the index are in
`~/Library/Application Support/Zetesis/`, one folder and one index file per library. A library that
already keeps a `_SEARCH/` folder goes on using it.

## Build

```bash
brew install xcodegen poppler djvulibre
brew install tesseract tesseract-lang   # optional: OCR for Greek scans
brew install llama.cpp                  # optional: search by meaning (plus the bge-m3 model)
xcodegen generate
xcodebuild -scheme Zetesis -configuration Release -derivedDataPath build/dd build
```

`python3 Scripts/make-icon.py` redraws the icon and the splash screen's key art.

## Tests

```bash
xcodebuild test -scheme Zetesis -destination 'platform=macOS' -derivedDataPath build/dd -only-testing:ZetesisTests
```

They are hostless and never open a window. `EngineIndexTests` builds a small index with the engine's own
code (`EngineTests/fixture_index.py`), so they need Python 3.10 or later. The engine's tests:

```bash
python3 EngineTests/test_engine.py
```

`Scripts/pre-commit` runs ruff and the engine's tests (a few seconds) when a commit touches the engine.
To use it: `ln -s ../../Scripts/pre-commit .git/hooks/pre-commit`.

## Release

Signed with Developer ID, notarized and stapled by the shared script in `biblioteca`:

```bash
APPLE_TEAM_ID=<your Team ID> ../biblioteca/Scripts/sign-and-notarize.sh build/dd/Build/Products/Release/Zetesis.app
```

The signed app and a DMG are written to `build/dd/Build/Products/Release/signed/`.
