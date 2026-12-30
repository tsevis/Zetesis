"""What "My Library" reports: books cited but not owned, and the same book in several files.

Run from the repository root:  python3 EngineTests/test_report.py  (or with pytest)
"""
import json
import os
import random
import subprocess
import sys
import tempfile
from pathlib import Path

os.environ["ZETESIS_LIBRARY"] = tempfile.mkdtemp()  # never the library the shell names: tests write in it
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "Engine"))

import build_index
import citations
import duplicates
import report

BIBLIOGRAPHY = "Tufte, Edward R. The Visual Display of Quantitative Information. Cheshire, CT: Graphics Press, 1983."
NOTE = "12. Edward R. Tufte, The Visual Display of Quantitative Information (London: Graphics Press, 1983), p. 9."
HARVARD = "Tufte, E. R. (1983) The Visual Display of Quantitative Information. New York: Graphics Press."


def _cited(text: str) -> list:
    return [(c.surname, c.title) for c in citations.find(text)]


def test_the_three_common_ways_to_cite_a_book_name_the_same_book():
    for text in (BIBLIOGRAPHY, NOTE, HARVARD):
        padded = f"Bibliography 1999. {text} 2001"
        assert _cited(padded) == [("tufte", "The Visual Display of Quantitative Information")], text


def test_a_long_run_of_capitals_does_not_stop_the_reading_of_a_book():
    # It was tried in every way that cuts it into names, and the report never came.
    code = "import citations; print(citations.find('A' * 250 + ' (London: Abcd, 1990). 1991'))"
    found = subprocess.run([sys.executable, "-c", code], capture_output=True, text=True, timeout=10, check=True,
                           env={**os.environ, "PYTHONPATH": str(Path(report.__file__).parent)})
    assert found.stdout.strip() == "[]"


def test_the_publisher_of_one_note_is_not_the_author_of_the_next():
    # "...(Oxford University Press, 1992). On X see Y" once made Oxford University Press an author.
    text = ("see Jay, Downcast Eyes (Oxford: Oxford University Press, 1992). On cultural differences see "
            "Jan Bremmer, A Cultural History of Gesture (London: Polity Press, 1991).")
    assert all("press" not in c.author.lower() and "1992" not in c.title for c in citations.find(text))


def test_a_publisher_before_a_title_is_not_its_author():
    assert _cited("1999. Oxford: Focal Press, Graphic Style (London: Thames, 1988).") == []


def test_a_title_ends_where_the_next_publisher_begins():
    text = "1999. Hollis, Richard. Graphic Design: A Concise History, London: Thames and Hudson. New York: Dover, 1994."
    assert _cited(text) == [("hollis", "Graphic Design: A Concise History")]


def _prose(seed: int, words: int = 400) -> str:
    rng = random.Random(seed)
    return " ".join("".join(rng.choice("abcdeghilmnoprstuv") for _ in range(rng.randint(5, 9))) for _ in range(words))


def _library(books: dict, sources: dict | None = None) -> tuple:
    """An index of {id: (title, author, pages)}, and the report made from it."""
    folder = Path(tempfile.mkdtemp())
    con = build_index.connect(folder / "index.db")
    con.executescript(build_index.SCHEMA)
    for book, (title, author, pages) in books.items():
        con.execute("INSERT INTO books(id, key, title, author, files, pages, text_stamp) VALUES(?, ?, ?, ?, '[]', ?, ?)",
                    (book, f"{title} ({author}) {book}", title, author, len(pages), f"{book}"))
        src = (sources or {}).get(book, "pdf")
        build_index.insert_pages(con, book, [{"src": src, "page": n, "text": t} for n, t in enumerate(pages, 1)])
    con.commit()
    build_index.finish(con)
    out = folder / "report.json"
    report.make(folder / "index.db", folder / "scan.db", out)
    return folder, json.loads(out.read_text())


def test_books_about_a_person_do_not_cite_a_book_named_after_that_person():
    cite = "Widmaier Picasso, Diana. Picasso: Art Can Only Be Erotic. Munich: Prestel, 2005."
    citing = {n: (f"Book {_prose(n, 2)}", f"Writer{n}", [_prose(n), f"Notes 1999 {cite} 2001"]) for n in range(1, 4)}
    about = {n: (f"Book {_prose(n, 2)}", f"Writer{n}", [f"{_prose(n)} Diana Widmaier Picasso on Picasso (1937) in Paris 1950"])
             for n in range(4, 9)}
    [picasso] = _library({**citing, **about})[1]["missing"]
    assert sorted(b["book"] for b in picasso["books"]) == [1, 2, 3]


def test_a_book_cited_by_several_is_missing_until_it_is_in_the_library():
    citing = {n: (f"Book {_prose(n, 2)}", f"Writer{n}", [_prose(n), f"Notes 1999 {BIBLIOGRAPHY} 2001"])
              for n in range(1, 5)}
    _, found = _library(citing)
    [tufte] = found["missing"]
    assert (tufte["title"], tufte["count"]) == ("The Visual Display of Quantitative Information", 4)
    assert sorted(b["book"] for b in tufte["books"]) == [1, 2, 3, 4]
    assert "\x02The Visual Display of Quantitative Information\x03" in tufte["books"][0]["passage"]
    owned = {**citing, 5: ("The visual display of quantitative information", "Edward Tufte", [_prose(5)])}
    assert _library(owned)[1]["missing"] == []


def test_a_book_the_library_has_is_tied_to_the_books_that_cite_it():
    # One citation is enough here: the library holding that very title and author confirms it.
    books = {1: ("Seeing", "Ann Lee", [_prose(1), f"Notes 1999 {BIBLIOGRAPHY} 2001"]),
             2: ("Drawing", "Bo Orr", [_prose(2)]),
             # A book that lists itself among its author's works does not cite itself.
             5: ("The visual display of quantitative information", "Edward Tufte",
                 [_prose(5), f"Also 1999 {HARVARD} 2001"])}
    assert _library(books)[1]["cited"] == [{"book": 5, "by": [1], "publisher": "Graphics Press", "year": "1983"}]


def _citing(n: int, cited: str) -> tuple:
    return (f"Book {_prose(n, 2)}", f"Writer{n}", [_prose(n), f"Notes 1999 {cited} 2001"])


THINKING = "Lupton, Ellen. Graphic Design Thinking. New York: Princeton Architectural Press, 2011."
THEORY = "Lupton, Ellen. Graphic Design Theory. New York: Princeton Architectural Press, 2009."
BASICS = "Lupton, Ellen. Graphic Design: The New Basics. New York: Princeton Architectural Press, 2008."


def test_a_book_is_not_cited_by_those_that_cite_another_title_that_begins_like_it():
    # The two titles share an author and their first two words, which is how citations are gathered.
    books = {1: _citing(1, THINKING), 2: _citing(2, THEORY), 3: _citing(3, THEORY),
             8: ("Graphic Design Thinking", "Ellen Lupton", [_prose(8)])}
    assert [(c["book"], c["by"]) for c in _library(books)[1]["cited"]] == [(8, [1])]


def test_of_two_books_that_begin_alike_the_one_cited_is_the_one_whose_whole_title_it_is():
    books = {1: _citing(1, BASICS), 8: ("Graphic Design Thinking", "Ellen Lupton", [_prose(8)]),
             9: ("Graphic Design The New Basics", "Ellen Lupton", [_prose(9)])}
    assert [(c["book"], c["by"]) for c in _library(books)[1]["cited"]] == [(9, [1])]
    # With only the other book in the library, nothing of it is cited.
    del books[9]
    assert _library(books)[1]["cited"] == []


def _ties(books: dict) -> list:
    return [(c["book"], c["by"]) for c in _library(books)[1]["cited"]]


def test_a_citation_of_another_work_with_nearly_the_same_title_is_not_of_this_book():
    graphic = "Heskett, John. A History of Modern Graphic Design. London: Thames and Hudson, 1980."
    second = "Kostof, Spiro. History of Western Architecture Volume 2. Oxford: Oxford University Press, 1985."
    assert _ties({1: _citing(1, graphic), 8: ("A History of Modern Industrial Design", "John Heskett", [_prose(8)])}) == []
    assert _ties({1: _citing(1, second), 8: ("History of Western Architecture Volume 1", "Spiro Kostof", [_prose(8)])}) == []
    # A title of two words is not a longer one that begins with it.
    assert _ties({1: _citing(1, BASICS), 8: ("Graphic Design", "Ellen Lupton", [_prose(8)])}) == []


def test_a_citation_names_the_book_of_its_author_and_not_one_of_the_same_title_by_another():
    jones = "Jones, Amy. A Short History of Modern Art. London: Phaidon, 1990."
    books = {1: _citing(1, jones), 8: ("A Short History of Modern Art", "Bob Smith", [_prose(8)])}
    assert _ties(books) == []
    books[9] = ("A Short History of Modern Art", "Amy Jones", [_prose(9)])
    assert _ties(books) == [(9, [1])]


def test_copies_of_one_book_count_once_among_the_books_that_cite():
    copy = [_prose(1), _prose(11), f"Notes 1999 {BIBLIOGRAPHY} 2001"]
    books = {1: ("Seeing", "Ann Lee", copy), 2: ("Seeing", "Ann Lee", copy),
             3: ("Drawing", "Bo Orr", [_prose(3), f"Notes 1999 {NOTE} 2001"]),
             4: ("Mapping", "Cy Poe", [_prose(4), f"Notes 1999 {HARVARD} 2001"])}
    [tufte] = _library(books)[1]["missing"]
    assert tufte["count"] == 3


def _groups(books: dict, sources: dict | None = None) -> set:
    return {(d["kind"], tuple(d["books"])) for d in _library(books, sources)[1]["duplicates"]}


def test_the_same_text_is_a_duplicate_and_the_same_title_alone_is_not():
    text = [_prose(n) for n in range(20, 26)]
    books = {1: ("African Textiles", "John Picton", [_prose(n) for n in range(1, 7)]),
             2: ("African Textiles", "John Gillow", [_prose(n) for n in range(7, 13)]),
             3: ("Just My Type", "Simon Garfield", text), 4: ("scan0042", "", text),
             5: ("Collected Works", "Various", [*text, *(_prose(n) for n in range(30, 60))])}
    assert _groups(books) == {("copy", (3, 4)), ("contained", (3, 5))}


def _misread(text: str, seed: int, share: float = 0.03) -> str:
    """The same page through another scan: some of its words are read with a wrong letter."""
    rng = random.Random(seed)
    return " ".join(w[:-1] + "x" if rng.random() < share else w for w in text.split())


SCAN = [_prose(n) for n in range(100, 130)]


def _two(ours: list, theirs: list) -> set:
    return _groups({1: ("Graphic Style", "Steven Heller", ours), 2: ("Graphic Style", "Steven Heller", theirs)})


def test_another_scan_of_one_edition_is_a_copy_with_a_cover_more_and_words_misread():
    assert _two(SCAN, ["Library stamp", *(_misread(page, n) for n, page in enumerate(SCAN))]) == {("copy", (1, 2))}


def test_the_imprint_tells_two_editions_whose_pages_are_the_same():
    front = "Graphic Style. Thames and Hudson."
    imprints = [("Second edition", "Fourth revised edition"), ("2nd ed.", "Third edn"), ("arXiv:1804.02827v1", "arXiv:1804.02827v2")]
    for one, other in imprints:
        assert _two([f"{front} {one}", *SCAN], [f"{front} {other}", *SCAN]) == {("edition", (1, 2))}, (one, other)


def test_what_only_one_imprint_says_leaves_the_edition_in_doubt():
    for said in ("ISBN 978-0-13-468599-1", "Second edition", "3rd ed. 2004", "Revised edition", "Copyright 2011"):
        assert _two([f"Graphic Style. {said}", *SCAN], ["Graphic Style.", *SCAN]) == {("text", (1, 2))}, said
    assert _two(["Copyright 1988", *SCAN], ["Copyright 2011", *SCAN]) == {("text", (1, 2))}
    # A book lists the ISBN of its earlier edition too, or an edition of another work of its author.
    assert _two(["ISBN 978-0-13-468599-1", *SCAN], ["ISBN 978-0-13-468599-1 ISBN 978-0-262-03384-8", *SCAN]) == {("text", (1, 2))}
    assert _two(["Second edition", *SCAN], ["Second edition. By the author: Basics, 8th edition", *SCAN]) == {("text", (1, 2))}


def test_another_isbn_makes_another_edition_only_of_another_text():
    # The same pages have one ISBN in print and another as an e-book.
    ours, theirs = "ISBN 978-0-13-468599-1", "ISBN 978-0-262-03384-8"
    assert _two([ours, *SCAN], [theirs, *SCAN]) == {("text", (1, 2))}
    assert _two([ours, *SCAN], [theirs, *SCAN[:24], *(_prose(n) for n in range(200, 208))]) == {("edition", (1, 2))}


def test_a_scan_of_two_pages_at_a_time_is_not_another_edition():
    pages = [_prose(n) for n in range(300, 350)]
    assert _two(pages, [f"{a} {b}" for a, b in zip(pages[::2], pages[1::2])]) == {("text", (1, 2))}


def test_an_edition_with_new_pages_or_a_part_of_the_book_is_not_a_copy():
    assert _two(SCAN, [*SCAN[:15], *(_prose(n) for n in range(200, 206)), *SCAN[15:]]) == {("text", (1, 2))}
    assert _two(SCAN, SCAN[:26]) == {("text", (1, 2))}
    # As many pages, but two are of other text.
    assert _two(SCAN, [*SCAN[:13], *(_prose(n) for n in range(200, 202)), *SCAN[15:]]) == {("text", (1, 2))}


def test_more_plates_or_another_order_of_the_pages_is_not_a_copy():
    plates = [f"Plate {n}" for n in range(1, 12)]
    assert _two(SCAN, [*SCAN, *plates]) == {("text", (1, 2))}
    assert _two(SCAN, [page for n in range(0, 30, 2) for page in (SCAN[n + 1], SCAN[n])]) == {("text", (1, 2))}


def test_the_chapters_of_an_epub_are_not_held_against_the_pages_of_a_pdf():
    pages = [_prose(n) for n in range(300, 366)]
    chapters = [" ".join(pages[n:n + 3]) for n in range(0, 66, 3)]
    book = ("Graphic Style", "Steven Heller")
    assert _groups({1: (*book, pages), 2: (*book, chapters)}, {2: "epub"}) == {("text", (1, 2))}


def test_the_same_text_set_on_other_pages_is_not_a_copy():
    words = " ".join(SCAN).split()
    reset = [" ".join(words[n:n + 410]) for n in range(0, len(words), 410)]
    assert "copy" not in {kind for kind, _ in _two(SCAN, reset)}


def test_files_with_too_little_text_to_compare_are_left_to_the_person():
    plates = [f"Plate {n}" for n in range(1, 40)]
    assert _two([*SCAN[:3], *plates], [*SCAN[:3], *plates]) == {("text", (1, 2))}


def test_two_copies_and_another_edition_are_not_one_group():
    first, fourth = [["Graphic Style. " + said, *SCAN] for said in ("First edition", "Fourth edition")]
    books = {n: ("Graphic Style", "Steven Heller", pages) for n, pages in enumerate((first, fourth, first, fourth), 1)}
    assert _groups(books) == {("copy", (1, 3)), ("copy", (2, 4)), ("edition", (1, 2, 3, 4))}


def test_two_editions_are_not_brought_together_by_a_file_that_may_be_either():
    said = ("Second edition", "Fourth edition", "")
    books = {n: ("Graphic Style", "Steven Heller", [f"Graphic Style. {one}", *SCAN]) for n, one in enumerate(said, 1)}
    assert _groups(books) == {("text", (1, 3)), ("text", (2, 3)), ("edition", (1, 2, 3))}


def test_a_work_of_very_many_files_is_left_to_the_person():
    # Every file is held against every other: a series under one title would take hours at each update.
    asked = []
    files = [[n] for n in range(1, 41)]
    assert duplicates._sorted_out(files, lambda a, b: asked.append((a, b)) or "copy") == [("text", list(range(1, 41)))]
    assert not asked


def test_the_words_of_a_title_are_not_taken_for_an_author():
    # "Painter, Designer, Architect" was once a book called Architect by Mr Painter, cited by 32.
    junk = "Painter, Designer. Architect of Things. London: Dover, 1967."
    books = {n: (f"The Painter and the Designer {_prose(n, 2)}", "Kurt Orr", [_prose(n), f"1999 {junk} 2001"])
             for n in range(1, 5)}
    assert _library(books)[1]["missing"] == []


def test_a_city_is_known_whatever_state_or_country_follows_it():
    # "Vancouver, BC", "Vancouver, Canada": each spelling alone was too rare to be taken for a place.
    book = "Bringhurst, Robert. The Elements of Typographic Style. {}: Hartley, 1992."
    places = ("London, England", "London, UK", "London, Ontario", "London, U.K")
    books = {n: (_prose(n, 2), "", [_prose(n), f"1999 {book.format(place)} 2001"]) for n, place in enumerate(places, 1)}
    assert [m["count"] for m in _library(books)[1]["missing"]] == [4]


def test_an_ordinary_phrase_is_not_a_mention_of_the_book_it_names():
    cite = "Koza, John. Genetic Programming. Cambridge, MA: MIT Press, 1992."
    phrase = "One variant is genetic programming, invented in 1988 by John Koza."
    books = {n: (_prose(n, 2), "", [_prose(n), f"1999 {cite} 2001" if n < 4 else phrase]) for n in range(1, 9)}
    [koza] = _library(books)[1]["missing"]
    assert koza["count"] == 3


def test_a_surname_of_several_words_is_found_in_the_index():
    # The index holds "O'Brien" as two words; joined into one, it was never found and the title was lost.
    cite = "O'Brien, Flann. The Third Policeman Returns. London: Picador, 1974."
    books = {n: (_prose(n, 2), "", [_prose(n), f"1999 {cite} 2001"]) for n in range(1, 5)}
    assert [m["count"] for m in _library(books)[1]["missing"]] == [4]
    owned = {**books, 5: ("The Third Policeman Returns", "Flann O'Brien", [_prose(5)])}
    assert _library(owned)[1]["missing"] == []


def test_a_passage_is_found_whatever_accents_it_is_printed_with():
    assert "\x02ΙΣΤΟΡΙΑ ΤΗΣ ΤΕΧΝΗΣ\x03" in (report.passage("Γκόμπριχ, ΙΣΤΟΡΙΑ ΤΗΣ ΤΕΧΝΗΣ, Αθήνα 1998", "Ιστορία της τέχνης") or "")


def test_a_passage_comes_from_the_pdf_before_the_markdown():
    # Markdown numbers its pages in its own way: its link opened the page before the passage.
    folder, _ = _library({1: ("Seeing", "", [_prose(1)])})
    con = build_index.connect(folder / "index.db")
    cited = "see Edward R. Tufte, {}The Visual Display of Quantitative Information{} (Cheshire, 1983)"
    for book, name in ((2, "Both"), (3, "Markdown only")):
        con.execute("INSERT INTO books(id, key, title, author, files, pages, text_stamp) VALUES(?, ?, ?, '', '[]', 2, 's')",
                    (book, name, name))
        rows = [{"src": "md", "page": 24, "text": cited.format("*", "*")}]
        build_index.insert_pages(con, book, rows + [{"src": "pdf", "page": 25, "text": cited.format("", "")}] * (book == 2))
    con.commit()
    found = report.mentions(con, "tufte", "The Visual Display of Quantitative Information")
    assert (found[2][0][1], found[3][0][1]) == (25, 24)
    assert found[3][0][2] == "…see Edward R. Tufte, \x02The Visual Display of Quantitative Information\x03 (Cheshire, 1983)…"


def test_an_interrupted_first_reading_goes_on_where_it_stopped():
    folder, _ = _library({n: (f"Book {_prose(n, 2)}", "", [_prose(n)]) for n in range(1, 5)})
    scan, read, original = folder / "again.db", [], report.read_book

    def stopping(con, book):
        if len(read) == 3:
            raise SystemExit
        read.append(book)
        return original(con, book)

    report.read_book, report.COMMIT_EVERY = stopping, 1
    try:
        report.make(folder / "index.db", scan, folder / "again.json")
    except SystemExit:
        pass
    finally:
        report.read_book = original
    before = list(read)
    report.read_book = lambda con, book: read.append(book) or original(con, book)
    try:
        report.make(folder / "index.db", scan, folder / "again.json")
    finally:
        report.read_book = original
    assert (before, read[3:]) == ([1, 2, 3], [4])


def test_volumes_of_one_work_are_not_editions_of_each_other():
    assert not duplicates.same_title("Shapes. Nature's Patterns, vol. 1", "Shapes. Nature's Patterns, vol. 2")
    # A part of a larger book is not an edition of it.
    assert not duplicates.same_title("The Anatomy of Pattern", "Ornamental Design, embracing The Anatomy of Pattern")
    assert duplicates.same_title("Grammar of the Shot", "Grammar of the Shot, Second Edition")


def test_only_changed_books_are_read_again():
    folder, _ = _library({n: (f"Book {_prose(n, 2)}", "", [_prose(n)]) for n in range(1, 5)})
    db, scan, out = folder / "index.db", folder / "scan.db", folder / "report.json"
    assert not report.make(db, scan, out)  # nothing changed: nothing written
    con = build_index.connect(db)
    con.execute("UPDATE books SET text_stamp = 'new' WHERE id = 2")
    con.commit()
    build_index.finish(con)
    read = []
    original = report.read_book
    report.read_book = lambda con, book: read.append(book) or original(con, book)
    try:
        assert report.make(db, scan, out)
    finally:
        report.read_book = original
    assert read == [2]


if __name__ == "__main__":
    failed = 0
    for name, test in [(n, f) for n, f in globals().items() if n.startswith("test_")]:
        try:
            test()
            print("ok  ", name)
        except Exception as e:  # noqa: BLE001 — report every failing test, not only the first
            failed += 1
            print("FAIL", name, type(e).__name__, e)
    sys.exit(1 if failed else 0)
