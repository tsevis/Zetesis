"""Which books the shop window may show: those the library's own books name, and never one it has.

Run from the repository root:  python3 EngineTests/test_vouch.py  (or with pytest)
"""
import sqlite3
import sys
from contextlib import closing

from test_report import _citing, _library, _prose  # also finds the engine

import isbn  # isort: skip
import ownership  # isort: skip
import report  # isort: skip
import vouch  # isort: skip

ALBERS = "Albers, Anni. On Weaving Cloth. Middletown: Wesleyan University Press, 1965."


def _shown(books: dict, *asked: tuple) -> list:
    """What is left of the asked (id, title, author, isbns) with these books in the library."""
    folder, _ = _library(books)
    with closing(sqlite3.connect(folder / "index.db")) as con:
        entries = [{"id": i, "title": t, "author": a, "isbns": n} for i, t, a, n in asked]
        found = vouch.vouched(con, entries, *vouch.last_report(folder / "report.json"))
    return [(f["id"], f["count"]) for f in found]


def test_a_book_no_own_book_names_is_not_shown():
    # The catalogue files Dracula under photographic fiction.
    books = {1: _citing(1, ALBERS), 2: _citing(2, ALBERS)}
    assert _shown(books, ("a", "On weaving cloth", "Anni Albers", []), ("d", "Dracula", "Bram Stoker", [])) == [("a", 2)]


def test_a_book_many_courses_assign_comes_back_unnamed_unless_the_library_has_it():
    asked = [{"id": "f", "title": "Modern Looms", "author": "Kenneth Frame", "isbns": [], "taught": True}]
    for own, wanted in ((("Hand Looms", "Some Body", [_prose(7)]), [("f", 0)]), (("Modern Looms", "Kenneth Frame", [_prose(7)]), [])):
        folder, _ = _library({1: own})
        with closing(sqlite3.connect(folder / "index.db")) as con:
            found = vouch.vouched(con, asked, *vouch.last_report(folder / "report.json"))
        assert [(f["id"], f["count"]) for f in found] == wanted, own


def test_a_book_the_library_has_is_known_by_its_isbn_in_every_entry_of_the_catalogue():
    own = ("scan0042", "", [f"{_prose(9)} ISBN 0-8195-3012-3"])
    books = {1: _citing(1, ALBERS), 2: own}
    entries = [("a", "On weaving cloth", "Anni Albers", ["9780819530127"]), ("b", "On Weaving Cloth", "Albers, Anni", [])]
    assert _shown({1: books[1]}, *entries) != []
    assert _shown(books, *entries) == []


def test_a_book_the_library_has_is_known_however_its_name_is_written():
    cited = "Lupton, Ellen. A Designer's Craft. New Haven: Yale University Press, 1985."
    asked = ("r", "A Designer's Craft", "Ellen Lupton", [])
    assert _shown({1: _citing(1, cited)}, asked) == [("r", 1)]
    for title, author in (("Ellen Lupton A Designer s Craft", "Ellen Lupton"), ("A Designers Craft", "Luptan, Ellen"),
                          ("A Designers Craft", "etc."), ("Lupton1985_A_Designers_Craft", "")):
        assert _shown({1: _citing(1, cited), 2: (title, author, [_prose(7)])}, asked) == [], title


def test_a_book_the_library_has_is_known_by_its_title_in_a_catalogue_s_longer_words():
    cited = "Speltz, Alexander. Styles of ornament, exhibited in designs, and arranged in historical order. New York: Grosset, 1936."
    long = "Styles of ornament, exhibited in designs, and arranged in historical order, with descriptive text"
    asked = ("s", long, "Speltz, Alexander; O'Conor, David", [])
    shown = {1: _citing(1, cited)}
    assert _own_title_is_known(shown, asked, ("Styles of Ornament", "Alexander Speltz"))
    assert _own_title_is_known(shown, asked, ("Speltz, Styles of ornament", ""))
    # The same first words go on to another book.
    assert not _own_title_is_known(shown, asked, ("Styles", "Alexander Speltz"))
    assert not _own_title_is_known(shown, asked, ("Styles of Ornament in Greek Vases", "Alexander Speltz"))
    assert not _own_title_is_known(shown, asked, ("Styles of Ornament", "Mary Baker"))


def test_a_book_without_an_author_is_known_by_its_whole_title():
    cited = "Reichardt, Jasia. Cybernetic Serendipity: The Computer and the Arts. London: Studio, 1968."
    asked = ("c", "Cybernetic Serendipity: The Computer and the Arts", "Reichardt, Jasia", [])
    shown = {1: _citing(1, cited)}
    assert _own_title_is_known(shown, asked, ("Cybernetic serendipity  The computer and the arts", ""))
    assert not _own_title_is_known(shown, asked, ("The computer and the arts", ""))


def test_a_book_named_by_a_code_is_known_by_the_code():
    cited = "Beman, Wooster. Solid Geometry. Boston: Ginn, 1896."
    asked = ("solidgeometry01bema", "Solid geometry", "Beman, Wooster Woodruff, 1850-", [])
    shown = {1: _citing(1, cited)}
    # The Internet Archive's own number, another scan's, and a museum's way to name a file.
    for name in ("solidgeometry01bema", "solidgeometry00bema", "Beman1896SolidGeometryMET"):
        assert _own_title_is_known(shown, asked, (name, "")), name
    assert not _own_title_is_known(shown, asked, ("solidgeometry00went", ""))


def test_a_title_a_catalogue_spelt_wrong_is_the_same_title():
    cited = "Delamotte, Freeman. The book of ornamental alphabets, ancient and medi\u00a9\u0152val. London: Lockwood, 1879."
    asked = ("d", "The book of ornamental alphabets, ancient and medi\u00a9\u0152val : from the eighth century", "Delamotte, F.", [])
    shown = {1: _citing(1, cited)}
    assert _own_title_is_known(shown, asked, ("The book of ornamental alphabets, ancient and mediaeval", "Delamotte, F."))
    assert not _own_title_is_known(shown, asked, ("The book of initial letters and ancient alphabets", "Delamotte, F."))


def test_a_book_is_known_under_the_name_of_its_series():
    cited = "Goethe, Johann. Theory of Colours. London: Murray, 1840."
    asked = ("g", "Goethe's Theory of Colours Translated from the German", "Johann Wolfgang von Goethe", [])
    shown = {1: _citing(1, cited), 3: _citing(3, "Goethe, Johann. Goethe's Theory of Colours Translated from the German. London: Murray, 1840.")}
    assert _own_title_is_known(shown, asked, ("Johann Goethe Classics: Theory of Colours", "Johann Wolfgang von Goethe"))


def test_another_book_of_the_same_author_is_not_taken_for_the_one_asked():
    has = _has
    assert not has("Principles of Macroeconomics", "Mankiw", ("Principles of Microeconomics", "Mankiw, N."))
    assert not has("The elements of Euclid book III", "Todhunter", ("The elements of Euclid book II", "Todhunter, I."))
    assert not has("Προχωρημένα θέματα σχεδίασης με AutoCAD Architecture", "Παππάς", ("Εισαγωγή στη χρήση του AutoCAD Architecture", "Παππάς, Γ."))
    assert not has("Introduction to Topology", "Smith", ("Smith_IntroductionToAlgebra", ""))
    assert not has("Arts and crafts, the Swedish movement", "Crawford", ("Arts and Crafts", "Alan Crawford"))
    assert not has("Graphis annual: 1960/61", "Herdeg", ("Graphis Annual", "Walter Herdeg"))
    assert not has("Graphic design", "Smith", ("Bauhaus: Graphic Design", "Anne Smith"))


def test_a_scan_s_number_is_the_whole_of_it_with_its_volume():
    own = ("solidgeometry01bema", "")
    assert _has("", "", own, "solidgeometry01bema")
    assert not _has("", "", own, "geometry01")
    assert not _has("Solid geometry", "Beman", own, "solidgeometry02bema")


def _has(title: str, surname: str, own: tuple, number: str = "") -> bool:
    folder, _ = _library({1: (*own, [_prose(7)])})
    with closing(sqlite3.connect(folder / "index.db")) as con:
        return ownership.Library(report.load_books(con)).has(title, surname, number)


def _own_title_is_known(shown: dict, asked: tuple, own: tuple) -> bool:
    """The asked book is shown to a library without it, and no longer when this title and author are in it."""
    assert _shown(shown, asked), "nothing names it"
    return _shown({**shown, 2: (*own, [_prose(7)])}, asked) == []


def test_a_volume_is_of_the_book_the_library_has():
    cited = "Smith, David. History of Numerals, Vol. 1. New York: Dover, 1958."
    asked = ("s", "History of Numerals, Vol. 1", "David Smith", [])
    assert _shown({1: _citing(1, cited)}, asked) == [("s", 1)]
    assert _shown({1: _citing(1, cited), 2: ("History of numerals ..", "Smith, David, 1860-1944", [_prose(7)])}, asked) == []


def test_the_end_of_a_name_or_an_abbreviation_is_not_taken_for_the_whole():
    cited = "Vonnegut, Kurt, Jr. Slaughterhouse Five. New York: Delacorte, 1969."
    own = ("Slaughterhouse Five", "Kurt Vonnegut", [_prose(7)])
    for author in ("Kurt Vonnegut Jr.", "Kurt Vonnegut (1922-2007)", "Kurt Vonnegut PhD", "Kurt Vonnegut et al."):
        asked = ("v", "Slaughterhouse Five", author, [])
        assert _shown({1: _citing(1, cited)}, asked) == [("v", 1)], author
        assert _shown({1: _citing(1, cited), 2: own}, asked) == [], author
    letter = "Calvino, who wrote to Mr Rossi in 1983, was tired."
    assert _shown({1: _citing(1, letter)}, ("p", "Mr. Palomar", "Italo Calvino", [])) == []


def test_only_a_volume_is_cut_from_a_title():
    assert report.bare_title("Uncle Tom Lives") == "Uncle Tom Lives"
    assert report.bare_title("Band Invincible") == "Band Invincible"
    assert report.bare_title("Costume, Vol. II: The Middle Ages") == "Costume"
    # The library's books cite the work, not one volume of it.
    cited = "Smith, David. History of Numerals. New York: Dover, 1958."
    assert _shown({1: _citing(1, cited)}, ("s", "History of Numerals, Vol. 1", "David Smith", [])) == [("s", 1)]


def test_a_list_of_other_books_at_the_end_is_not_the_library_s():
    series = "Also in this series: ISBN 0-8195-3012-3, ISBN 0-306-40615-2, ISBN 0-19-852663-6, ISBN 0-14-044913-2"
    own = ("Another Book", "Some Body", [_prose(n) for n in range(20, 40)] + [series])
    asked = ("a", "On weaving cloth", "Anni Albers", ["9780819530127"])
    assert _shown({1: _citing(1, ALBERS), 2: own}, asked) == [("a", 1)]


def test_a_school_or_museum_is_no_author():
    # "Mosaics", a yearbook of the Virginia Female Institute, and every page about an institute and its mosaics.
    page = "The German Archaeological Institute. Mosaics. 1912."
    assert _shown({1: _citing(1, page)}, ("m", "Mosaics", "Virginia Female Institute", [])) == []


def test_the_subject_of_a_book_is_not_a_short_title_near_its_author():
    asked = ("t", "Typography", "Emil Ruder", [])
    talk = "In 1967 Ruder, who had taught in Basel for many years and to many people, saw that Typography had changed by 1970."
    cites = "Ruder, Emil. Typography. Teufen: Niggli, 1967."
    assert _shown({1: _citing(1, talk)}, asked) == []
    assert _shown({1: _citing(1, cites)}, asked) == [("t", 1)]


def test_a_city_or_a_longer_title_does_not_vouch_for_a_short_one():
    flusser = "Flusser, Vilem. Towards a Philosophy of Photography. London: Reaktion, 1983."
    book = ("l", "Photography", "Barbara London", [])
    assert _shown({1: _citing(1, flusser)}, book) == []
    assert _shown({1: _citing(1, "London, Barbara, and John Upton. Photography. Boston: Little, Brown, 1976.")}, book) == [("l", 1)]


def test_only_a_true_isbn_counts():
    assert isbn.on_page("ISBN 0-8195-3012-3") == {"9780819530127"}
    assert isbn.on_page("ISBN 0-8195-3012-2") == set()
    assert isbn.on_page("0-8195-3012-3") == set()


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
