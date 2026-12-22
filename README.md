# Zetesis

<img src="documents/icon.png" width="128" align="right" alt="Zetesis' icon: a Greek lowercase zeta with a book leaning on it, on terracotta.">

A native macOS app that searches inside every book of a large personal library: PDF (scanned
ones too), EPUB, DjVu, Word, RTF, OpenDocument, plain text and folders of Markdown with images. Any
folder of books works, Calibre libraries included, and nothing in it is moved or written to. Named after *zetesis* (ζήτησις), the ancient
philosophers' word for inquiry: the search that goes on until it finds.

**Version 1.2.** SwiftUI, macOS 15 or later. The interface is in English, Greek, Italian, German,
French, Spanish, Portuguese, Dutch and Ukrainian: English at first, the others from Settings.

![Books on shelves during a search for "mosaic": the books with the most matching pages have turned to show their covers, each with its number of pages, and the rest have faded.](documents/screenshots/shelves-search.jpg)

<table>
  <tr>
    <td width="50%"><img src="documents/screenshots/shelves-wall.jpg" alt="The whole library as a wall of small covers, by topic and in the order of their colours."></td>
    <td width="50%"><img src="documents/screenshots/shelves-covers.jpg" alt="A topic's books on shelves with their covers facing out, in proportion to their real sizes."></td>
  </tr>
</table>

![Searching for "acanthus": 145 books with matches, each with the pages and passages where the word appears, and the chosen book's matching pages on the right.](documents/screenshots/search.png)

<table>
  <tr>
    <td width="50%"><img src="documents/screenshots/reader.png" alt="The reader, opened at a matching page with the word highlighted and every other matching page listed beside it."></td>
    <td width="50%"><img src="documents/screenshots/settings.png" alt="Settings, in the main window: the folders of the library, with pages for updates, search by meaning, language and help."></td>
  </tr>
</table>

How to use it, from the first launch to the shelves: **[the manual](MANUAL.md)**.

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
  folder, or the folder's name when it holds several books; otherwise the topic the books most like it
  clearly agree on. When they do not agree it stays unsorted and the app offers the likeliest topics.
  Automatic topics are marked ✨ until you confirm or change them. The **+** beside Topics makes a new,
  empty topic. To file books, drag them from the list onto a topic in the sidebar (⌘- or ⇧-click selects
  several), or use a book's topic menu. Right-click a topic, or use its … button, to rename it, merge it into another, or
  remove it: you see first where its books would go. ⌘Z undoes any of these. On request, a `_Topics/`
  folder in the library holds the same grouping as symlinks. Nothing is moved.
- **Shelves.** The switch in the toolbar puts the books on shelves. One slider (or a pinch, or ⌘+ and ⌘−)
  goes from the whole library as a wall of covers, in colour order within each topic, to spines as thick as
  the books have pages, to covers facing out. A search turns the books with the most matching pages to
  show their covers, with the number of pages, and dims the rest. Click a book to open it beside the
  shelves, double-click to read it, drag across it to leaf through its pages, ⌥-drag it onto a topic to file it. Covers come from the PDFs, are made
  once in the background and kept in `~/Library/Caches/com.tsevis.zetesis`; a book without one gets a
  cloth binding with its title.
- **Suggestions.** One place for what Zetesis would change: automatic topics the neighbouring books
  disagree with, unsorted books with up to three topics each, and groups of books inside a topic that
  could have a topic of their own, with the words their titles share. Nothing happens until you say so,
  and a topic you chose or confirmed is never questioned. Each book also lists its **similar books**.
  These need llama.cpp and the bge-m3 model (see Search by meaning), but not the hours that describing
  every page takes. Without them, new books are sorted by the words they share with the others.
- **My Library.** What the library lacks and what it has twice. *Missing* lists the books that several of yours
  cite in their notes and bibliographies but the library does not have, the most cited first, with every
  passage that names them. *Duplicates* finds the same book in several files by the text they share, whatever they
  are called: the same file, another scan or edition, or one book inside another. Files are only shown, never moved
  or deleted. The bibliographies are read by rules, so a few entries are wrong: “Not Interested” hides them.
- **Scanned books.** PDFs whose pages are mostly images are read with macOS's text recognition, in
  the background after the normal update, the ones with the least text first. A book becomes
  searchable as soon as it is done. Vision reads Latin and Cyrillic scripts, Chinese, Japanese,
  Korean, Arabic and others, but not Greek. For Greek, monotonic and polytonic, install Tesseract
  (`brew install tesseract tesseract-lang`): pages Vision is unsure of and that Tesseract sees as
  Greek are read by Tesseract, and so is every page of a book with a Greek title. Without it, books
  with Greek titles wait for it instead of getting garbled text.
- **First steps.** A guide opens at the first launch: choose the folders, see what is in them, and learn what
  Zetesis does while it reads them. It is in the Help menu afterwards.
- **Several folders.** A library can have more than one folder, on more than one disk.
- **Other formats.** MOBI, FB2, CBZ, XPS and other books Zetesis does not read are listed, and a button opens
  them in [Biblioteca](https://github.com/tsevis/biblioteca), which turns them into PDF; without it, the button
  leads to its page.
- **Export.** Every book that matches a search can be saved as one Markdown file, with its best
  passages and `file://` links to the exact PDF pages.
- **Always current.** While the app is open, a book copied into the library is indexed once the copy
  has finished. A LaunchAgent, switched on in Settings, does the same while the app is closed. Only
  new or changed books are processed.
- **Works without the disk.** The index lives on the internal disk, so search still works when the
  library's external drive is unplugged. Opening files needs the drive.

## How it is built

- `Engine/` (Python 3.10+, standard library only; the app carries its own Python). It scans the library, extracts text per page
  (`pdftotext` and `pdfinfo` from poppler, or PDFKit where poppler is not installed; `djvutxt` from djvulibre for DjVu, macOS's `textutil` for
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
- Topics. The engine (`book_vectors.py`) keeps one bge-m3 vector per book, made from its title, its author
  and passages from six places in its text, in a small database beside the index. The fifteen nearest
  sorted books vote; a book is filed when one topic has at least 0.6 of the vote and the nearest book's
  similarity is at least 0.7. On the 1,114 hand-checked books of a 1,771-book library, filing each from
  the others, this filed 648 and got 616 right. The app applies the same rule (`TopicAdvisor`) and finds
  the groups with k-means inside each topic (`TopicGroups`).
- My Library. `report.py` reads each book once for its citations (`citations.py`: a place, a publisher and a year,
  then the author and title before them) and for a sketch of its phrases (`duplicates.py`), and keeps both beside
  the index, so only new or changed books are read again. A title that two bibliographies agree on is counted through
  the full-text index, near its author's name.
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
brew install xcodegen
Scripts/fetch-python.sh                 # the Python that ships inside the app (Apple Silicon)
brew install poppler djvulibre           # optional: poppler for PDF, djvulibre for DjVu books
brew install tesseract tesseract-lang   # optional: OCR for Greek scans
brew install llama.cpp                  # optional: search by meaning (plus the bge-m3 model)
xcodegen generate
xcodebuild -scheme Zetesis -configuration Release -derivedDataPath build/dd build
```

`Scripts/art/scene.py` renders the shelf and the icon in Blender; its first lines say how.

## Tests

```bash
xcodebuild test -scheme Zetesis -destination 'platform=macOS' -derivedDataPath build/dd -only-testing:ZetesisTests
```

They are hostless and never open a window. `EngineIndexTests` builds a small index with the engine's own
code (`EngineTests/fixture_index.py`), so they need Python 3.10 or later. The engine's tests:

```bash
python3 EngineTests/test_engine.py
python3 EngineTests/test_report.py
```

`Scripts/pre-commit` runs ruff and the engine's tests (a few seconds) when a commit touches the engine.
To use it: `ln -s ../../Scripts/pre-commit .git/hooks/pre-commit`.

## Release

Signed with Developer ID, notarized and stapled by the shared script in `biblioteca`:

```bash
APPLE_TEAM_ID=<your Team ID> ../biblioteca/Scripts/sign-and-notarize.sh build/dd/Build/Products/Release/Zetesis.app
```

The signed app and a DMG are written to `build/dd/Build/Products/Release/signed/`.

## Licence

The code is released under the [MIT License](LICENSE). The name Zetesis and its icon are not covered by it: a modified
version should go by another name and icon.
