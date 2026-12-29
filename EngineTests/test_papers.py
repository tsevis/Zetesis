"""Papers told from books, their titles and authors, and which of them cite which.

Run from the repository root:  python3 EngineTests/test_papers.py  (or with pytest)
"""
import json
import os
import sys
import tempfile
import time
from pathlib import Path

os.environ["ZETESIS_LIBRARY"] = tempfile.mkdtemp()  # never the library the shell names: tests write in it
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "Engine"))

import build_index
import papers
import references
from paper_facts import abstract_of, is_named_on, names_in_order
from paper_title import head_of

HAUSNER = "Simulating Decorative Mosaics"
FRONT = ("COMPUTER GRAPHICS Proceedings, Annual Conference Series, 2001\n\n{title}\n{author}\nUniversity of Toronto\n\n"
         "Abstract\nThis paper is about {words}, and the way it is done.")
LIST = ("REFERENCES\n[1] Hausner, A. {hausner}. In Proceedings of ACM SIGGRAPH 2001, 573-580.\n"
        "[2] P. Haeberli. Paint by numbers: Abstract image represen-\ntations. Computer Graphics, 24(4), 1990.\n"
        "[3] T. Saito and T. Takahashi. Comprehensible rendering of shapes. Computer Graphics, 1990.")


def _library(items: list) -> dict:
    """The papers of an index of [(key, title, author, pages)]; ids count from 1."""
    folder = Path(tempfile.mkdtemp())
    con = build_index.connect(folder / "index.db")
    con.executescript(build_index.SCHEMA)
    for book, (key, title, author, pages) in enumerate(items, 1):
        con.execute("INSERT INTO books(id, key, title, author, files, pages, text_stamp) VALUES(?, ?, ?, ?, '[]', ?, 's')",
                    (book, key, title, author, len(pages)))
        build_index.insert_pages(con, book, [{"src": "pdf", "page": n, "text": t} for n, t in enumerate(pages, 1)])
    con.commit()
    build_index.finish(con)
    out = folder / "papers.json"
    assert papers.make(folder / "index.db", out)
    assert not papers.make(folder / "index.db", out), "made again though nothing changed"
    return json.loads(out.read_text())


def _paper(name: str, title: str, author: str, cites: str = HAUSNER) -> tuple:
    return (name, name, "", [FRONT.format(title=title, author=author, words=title.lower()), LIST.format(hausner=cites)])


def test_a_paper_is_told_from_a_book_and_from_a_short_book():
    book = ("Mosaics", "Mosaics", "A. Writer", ["Mosaics. ISBN 0-500-00000-0. University Press", "Bibliography\nMany books."])
    long = ("Thesis", "Thesis", "", [FRONT.format(title="A Thesis", author="A. Student", words="a thesis")] * (papers.MAX_PAGES + 1))
    found = _library([_paper("Hausner2001", HAUSNER, "Alejo Hausner"), book, long])
    assert [(p["book"], p["sure"]) for p in found["papers"]] == [(1, True)]


def test_a_paper_is_read_by_the_title_of_its_first_page_not_the_name_of_its_file():
    [paper] = _library([_paper("Hausner2001_Simulating_Mosaics", HAUSNER, "Alejo Hausner")])["papers"]
    assert (paper["title"], paper["author"], paper["year"]) == (HAUSNER, "Alejo Hausner", "2001")


def test_a_title_runs_over_its_lines_and_stops_at_the_names():
    page = "ACM TRANSACTIONS\n\nParallel Prototyping Leads to Better\nDesign Results, More Divergence,\nand Self-Efficacy\nSteven P. Dow, Alana Glassco\n"
    text = page + "Abstract\nparallel prototyping leads to better design results and more divergence"
    assert head_of("Dow2010_Parallel_Prototyping", page, text) == (
        "Parallel Prototyping Leads to Better Design Results, More Divergence, and Self-Efficacy", "Steven P. Dow, Alana Glassco")


def test_papers_are_tied_to_the_papers_they_cite_even_when_a_title_is_broken_over_lines():
    found = _library([_paper("Hausner2001", HAUSNER, "Alejo Hausner", "Another Work Altogether Here"),
                      _paper("Later2003", "Rendering Traditional Mosaics Again", "Gershon Elber", "Simulating Decora-\ntive Mosaics")])
    assert {p["book"]: p["cites"] for p in found["papers"]} == {1: [], 2: [1]}


def test_a_short_title_is_cited_only_beside_its_author():
    def paper(title: str, author: str) -> papers.Paper:
        return papers.Paper(1, True, title, author, "", "", "", "", "")
    lists = references.squeeze("R. Dalal. Surface Mosaics in architecture. 2004. Y. Lai. Surface Mosaics. 2006")
    assert not papers.names_it(lists, paper("Surface Mosaics", "Someone Else"))
    assert papers.names_it(references.squeeze("Y. Lai. Surface Mosaics. 2006"), paper("Surface Mosaics", "Y. Lai"))


def test_a_work_that_three_papers_cite_and_the_library_lacks_is_missing():
    citing = [_paper(f"Paper{n}", f"On Decorative Mosaics of Kind {name}", f"Writer {name}")
              for n, name in enumerate(("Alpha", "Beta", "Gamma"))]
    found = _library(citing)["missing"]
    titles = {m["title"]: m["by"] for m in found}
    assert titles["Paint by numbers: Abstract image representations"] == [1, 2, 3]
    owned = _library([*citing, _paper("Haeberli", "Paint by Numbers: Abstract Image Representations", "Paul Haeberli")])
    assert not any("Paint" in m["title"] for m in owned["missing"])


def test_the_title_of_an_entry_is_not_its_publisher_or_its_journal():
    ways = {
        "Kuglin, C.D., and Hines, D.C. 1975. The phase correlation image alignment method. In Proc. IEEE Conf. 163-165.":
            "The phase correlation image alignment method",
        "S. Battiato and G. Gallo, “A Survey of Digital Mosaic Techniques,” Proc. of Eurographics Italian Chapter, 2006.":
            "A Survey of Digital Mosaic Techniques",
        "HAEBERLI P.: Paint by numbers: Abstract image representations. Computer Graphics 24, 4 (1990), 207–214.":
            "Paint by numbers: Abstract image representations",
    }
    assert {e: references.read(e).title for e in ways} == ways
    assert references.read("Silvers, R. Photomosaics. Henry Holt and Company Press, 1997.") is None


def test_a_list_goes_on_under_the_heading_repeated_on_its_next_page():
    page = "\n".join(f"[{n}] A. Writer. A long enough title of work {n}. Journal of Things, 1990." for n in range(1, 9))
    text = "1. Introduction\nWords.\nREFERENCES\n" + page + "\nREFERENCES\n" + page.replace("[", "[1")
    assert len(references.entries(references.listed(text))) == 16


def test_a_short_title_of_the_library_does_not_hide_longer_works():
    longer = "Information visualization for search interfaces"
    items = [_paper(f"P{n}", f"Something Quite Different Number {w}", "B. Writer", longer) for n, w in enumerate(["One", "Two", "Six"])]
    for own, is_missing in (("Information Visualization", True), ("Information Visualization for Search Interfaces, 2nd", False)):
        found = _library([*items, ("Own", own, "", ["ISBN 0-500-00000-0"])])
        assert (longer in [m["title"] for m in found["missing"]]) == is_missing, own


def test_the_people_under_a_title_are_not_taken_for_it():
    page = ("COMPUTER GRAPHICS forum\nFast Rendering of Image Mosaics\nNenad Markus1 , Marco Fratarcangeli2\n"
            "{nenad.markus, marco.fratarcangeli}@fer.hr\nAbstract\nfast rendering of image mosaics")
    # Their addresses hold their names in small letters.
    assert head_of("Fast_Rendering_of_Image", page, page) == ("Fast Rendering of Image Mosaics", "Nenad Markus, Marco Fratarcangeli")
    # A file is often named after them.
    page = "Form Follows Algorithm and Patterns\nVarlik Yucel1 and Ilke Yildan2\nAbstract\nthe form of patterns follows an algorithm"
    assert head_of("Yucel_Yildan", page, page)[0] == "Form Follows Algorithm and Patterns"


def test_the_first_sentence_of_a_paper_is_not_its_title():
    page = ("Block Substitution, Part 1: Basic Concepts\nIntuition tells us that it takes a complex system to produce complex results. This\n"
            "intuition turns out to be incorrect: very complex results can\nbe produced by simple systems in which\nsimple rules are applied\n")
    assert head_of("gre_bs1", page, page)[0] == "Block Substitution, Part 1: Basic Concepts"


def test_a_title_in_capitals_is_set_in_small_letters_but_for_its_acronyms():
    page = "GENERATING ASCII MOSAICS: AN EMPIRICAL STUDY\nNICHOLAS TRAN\nAbstract\ngenerating mosaics of ASCII letters, an empirical study"
    assert head_of("298151", page, page) == ("Generating ASCII Mosaics: An Empirical Study", "Nicholas Tran")


def test_whoever_saved_the_file_is_not_the_author():
    name, title, _, pages = _paper("Hausner2001", HAUSNER, "Alejo Hausner")
    [paper] = _library([(name, title, "Some Reader", pages)])["papers"]
    assert paper["author"] == "Alejo Hausner"


def test_a_paper_is_not_older_than_the_works_it_cites():
    old = _paper("quilting", "Image Quilting for Texture Transfer", "Alexei Efros")
    pages = [old[3][0].replace("2001", "1950") + "\nPresented in 1998.", old[3][1]]
    assert _library([(*old[:3], pages)])["papers"][0]["year"] == "1998"
    assert _library([(*old[:3], [pages[0].replace("1998", "1960"), pages[1]])])["papers"][0]["year"] == ""


def test_the_other_papers_tell_a_papers_title_and_year():
    own = ("scan", "Untitled Document", "", ["NOISE 77\nSimulating Decora-\ntive Mosaics\nAbstract\nTiles.", "REFERENCES\n[1] None."])
    found = _library([own, *(_paper(f"P{n}", f"Something Quite Different {n}", "B. Writer") for n in ("One", "Two"))])["papers"]
    assert (found[0]["title"], found[0]["year"], found[0]["author"]) == (HAUSNER, "2001", "A. Hausner")
    assert [p["cites"] for p in found[1:]] == [[1], [1]]


def test_what_a_paper_is_about_is_its_abstract_alone():
    page = "A Title Here\nABSTRACT\nThis paper presents a method for simu-\nlating decorative tile mosaics, long enough to be one.\n1. Introduction\nMuch else."
    assert abstract_of(page) == "This paper presents a method for simulating decorative tile mosaics, long enough to be one."
    assert abstract_of("A Title\nAbstract\nShort.\nIntroduction\nWords and words and words.") == ""


def test_what_a_paper_is_about_does_not_begin_in_the_middle_of_a_sentence():
    page = "A Title\nAbstract\n\nfacts, a column of the page that was read too soon.\n\nThis paper presents a method for simulating decorative mosaics.\n1 Introduction"
    assert abstract_of(page) == "This paper presents a method for simulating decorative mosaics."
    assert abstract_of("A Title\nAbstract\nsquares, Fourier transform, assignment problem, and more of it.\n1 Introduction") == ""


def test_a_title_of_one_word_that_the_library_has_is_kept():
    page = "Making pictures with small photographs\nRobert Silvers\nAbstract\nmaking pictures with small photographs"
    assert head_of("Photomosaics", page, page, is_file=False)[0] == "Photomosaics"
    assert head_of("Optimising C++ Templates", page, page, is_file=False)[0] == "Optimising C++ Templates"


def test_no_author_is_lost_when_surnames_stand_first():
    assert names_in_order("Battiato, S., Di Blasi, G., Farinella, G. M.") == "S. Battiato, G. Di Blasi, G. M. Farinella"
    assert names_in_order("Kim, J., Pellacini, Fabio") == "Kim, J., Pellacini, Fabio"


def test_an_author_with_a_short_surname_is_known_by_the_whole_name():
    assert is_named_on("Wei Li", "A Title\nWei Li\n") and not is_named_on("Wei Li", "A Title\nAlice Lisbon\n")


def test_the_page_an_archive_puts_before_a_paper_is_not_its_first():
    name, title, author, pages = _paper("Hausner2001", HAUSNER, "Alejo Hausner")
    cover = f"# [{HAUSNER}](https://www.researchgate.net/publication/2906640)\n\nCITATIONS 219\n\n[SEE PROFILE](https://www.researchgate.net/profile)"
    assert _library([(name, title, author, [cover, *pages])])["papers"][0]["front"] == 2
    assert _library([(name, title, author, pages)])["papers"][0]["front"] == 1


def test_a_page_of_empty_lines_does_not_hold_the_engine():
    began = time.monotonic()
    for text in ("\n" * 20000, ".\n" * 10000):
        references.listed(text), references.entries(text), papers.marks(text, text, False, 9)
    head_of("name", "jan" * 20000, "")
    abstract_of("Abstract\n" + "a-\n" * 20000)
    assert time.monotonic() - began < 3


if __name__ == "__main__":
    for name, test in list(globals().items()):
        if name.startswith("test_"):
            test()
            print("ok", name)
