"""The librarians' numbers of the library's books:  python3 EngineTests/test_catalogue.py"""
import json
import os
import sqlite3
import sys
import tempfile
from pathlib import Path

os.environ["ZETESIS_LIBRARY"] = tempfile.mkdtemp()  # never the library the shell names: tests write in it
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "Engine"))

import catalogue
import classify_new
import witnesses
from test_engine import _axis, _described, _shelf

WEAVING, TYPE = "9780306406157", "9780819530127"


def _doc(title: str, author: str = "", isbns: tuple = (), ddc: tuple = (), lcc: tuple = ()) -> dict:
    return {"title": title, "author_name": [author], "isbn": list(isbns), "ddc": list(ddc), "lcc": list(lcc)}


def _book(key: str, title: str, author: str = "") -> dict:
    return {"id": abs(hash(key)) % 10**6, "key": key, "title": title, "author": author, "pages": 200}


def _answer(question: dict, *docs: dict) -> dict:
    return {**question, "answer": json.dumps({"docs": list(docs)})}


def test_a_book_is_asked_by_isbn_then_by_title_and_never_again():
    books = [_book("a", "Hand Weaving (Black, Mary)", "Black, Mary"), _book("b", "Modern Type", "Jan Dow")]
    isbns = {"a": [WEAVING]}
    first = catalogue.questions(books, {}, isbns)
    assert [(q["by"], q["keys"]) for q in first] == [("isbn", ["a"]), ("title", ["b"])]
    assert first[0]["query"] == f"isbn:({WEAVING})"
    assert first[1]["query"] == "(title:(modern AND type) AND author:dow)"
    # The ISBN is unknown to the catalogue, and the other book is found.
    known = catalogue.kept({}, books, isbns, [_answer(first[0]), _answer(first[1], _doc("Modern type", "Jan Dow", ddc=("686.22",)))])
    second = catalogue.questions(books, known, isbns)
    assert [(q["by"], q["keys"]) for q in second] == [("title", ["a"])]
    known = catalogue.kept(known, books, isbns, [_answer(second[0])])
    assert catalogue.questions(books, known, isbns) == []
    assert catalogue.numbers(known) == {"b": witnesses.classes(["686.22"], [])}


def test_a_book_with_another_title_or_author_is_not_taken_for_it():
    book = _book("a", "Modern Type", "Jan Dow")
    question = catalogue.questions([book], {}, {})[0]
    strangers = [_doc("Modern Type", "Ann Roe", ddc=("1",)), _doc("Type", "Jan Dow", ddc=("2",)), _doc("Modern Type", "", ddc=("3",))]
    assert catalogue.numbers(catalogue.kept({}, [book], {}, [_answer(question, *strangers)])) == {}


def test_the_exact_title_is_taken_before_a_longer_one():
    book = _book("a", "Modern Type", "Jan Dow")
    longer = _doc("Modern Type for Children", "Jan Dow", ddc=("372.6",), lcc=("LB-1573",))
    answer = _answer(catalogue.questions([book], {}, {})[0], longer, _doc("Modern type : a history", "Jan Dow", ddc=("686",)))
    assert catalogue.numbers(catalogue.kept({}, [book], {}, [answer])) == {"a": witnesses.classes(["686"], [])}


def test_an_author_in_the_files_name_is_used_where_the_file_gives_none():
    # Many downloaded files are called "Title (Author)", with the site they came from as the author.
    book = _book("a", "Batik Dyeing (Ida Strawn Baker, Walter Baker)", "z-library.sk, 1lib.sk")
    assert catalogue.questions([book], {}, {})[0]["query"] == "(title:(batik AND dyeing) AND author:baker)"
    assert catalogue.questions([_book("b", "Batik Dyeing", "z-library.sk, 1lib.sk")], {}, {}) == []


def test_a_broken_answer_is_asked_again():
    # A page of an error, or half an answer: taken for "not found", the book would never be asked about again.
    book = _book("a", "Modern Type", "Jan Dow")
    question = catalogue.questions([book], {}, {})[0]
    for answer in ("<html>", '{"error": "busy"}', '{"docs": 3}'):
        assert catalogue.kept({}, [book], {}, [{**question, "answer": answer}]) == {}
    odd = _answer(question, {"title": None, "author_name": None}, {"title": "Modern Type", "author_name": ["Jan Dow"], "ddc": [5, "686.22"]})
    assert catalogue.numbers(catalogue.kept({}, [book], {}, [odd])) == {"a": witnesses.classes(["686.22"], [])}


def test_a_common_title_does_not_write_off_the_books_asked_with_it():
    # The answer is cut at a number of entries: those of one title can fill it.
    books = [_book("a", "Design", "Jan Smith"), _book("b", "Hand Weaving", "Mary Black")]
    question = catalogue.questions(books, {}, {})[0]
    answer = {**question, "answer": json.dumps({"numFound": 900, "docs": [_doc("Design", "Jan Smith", ddc=("745.4",))] * 3})}
    known = catalogue.kept({}, books, {}, [answer])
    assert [q["keys"] for q in catalogue.questions(books, known, {})] == [["b"]]
    alone = {**catalogue.questions(books, known, {})[0], "answer": json.dumps({"numFound": 900, "docs": []})}
    assert catalogue.questions(books, catalogue.kept(known, books, {}, [alone]), {}) == []


def test_a_list_of_the_authors_other_books_does_not_give_their_numbers():
    book = _book("a", "Hand Weaving", "Mary Black")
    question = catalogue.questions([book], {}, {"a": [WEAVING, TYPE]})[0]
    docs = [_doc("Modern Type", "Mary Black", [TYPE], ("686.224",), ("Z-0250",)), _doc("Hand weaving", "Mary Black", ["0-306-40615-2"], ("746",))]
    assert catalogue.numbers(catalogue.kept({}, [book], {"a": [WEAVING, TYPE]}, [_answer(question, *docs)])) == {"a": witnesses.classes(["746"], [])}


def test_an_answer_made_to_do_harm_is_only_not_understood():
    book = _book("a", "Modern Type", "Jan Dow")
    question = catalogue.questions([book], {}, {})[0]
    assert catalogue.kept({}, [book], {}, [{**question, "answer": "[" * 100_000}]) == {}
    odd = _doc("Modern Type", "Jan Dow", ddc=("\ud800", "686.2"), lcc=("A" + "1" * 5000, *["TT-0848"] * 10_000))
    known = catalogue.kept({}, [book], {}, [_answer(question, odd)])
    assert catalogue.numbers(known)["a"] >= witnesses.classes(["686.2"], ["TT-0848"])
    assert len(json.dumps(known, ensure_ascii=False).encode()) < 5000


def test_a_short_paper_without_an_isbn_is_not_asked_about():
    # A contract, a curriculum vitae: no library has numbered them, and nobody else need hear of them.
    contract = {**_book("a", "Lease of the studio", "Jan Dow"), "pages": 6}
    assert catalogue.questions([contract], {}, {}) == []
    assert [q["by"] for q in catalogue.questions([contract], {}, {"a": [TYPE]})] == ["isbn"]


def test_a_book_that_cannot_be_asked_about_does_not_keep_the_others_waiting():
    book = _book("a", "552001")
    assert catalogue.questions([book], {}, {}) == []
    assert catalogue.is_done(book, catalogue.nothing_to_ask_with([book], {}, {}))


def test_a_renamed_book_is_asked_about_again():
    book = _book("a", "Scan 12", "Jan Dow")
    known = catalogue.kept({}, [book], {}, [_answer(catalogue.questions([book], {}, {})[0])])
    assert catalogue.questions([book], known, {}) == []
    assert catalogue.questions([{**book, "title": "Modern Type"}], known, {}) != []


def test_a_title_cannot_add_words_of_its_own_to_the_question():
    tricky = _book("a", 'Type" OR author:(x) AND NOT [1 TO *]', "Dow) OR title:(roe")
    query = catalogue.questions([tricky], {}, {})[0]["query"]
    assert query == "(title:(type AND author) AND author:roe)"


def test_the_numbers_decide_where_the_text_does_not():
    shelves = {"Textiles": _axis(1, 0, 0.5), "Maths": _axis(0, 1, 0.5)}
    vectors = _described({**{f"{t}{n}": v for t, v in shelves.items() for n in range(3)}, "new": _axis(1, 1, 0.5)})
    topics = {f"{t}{n}": {"topic": t} for t in shelves for n in range(3)}
    numbers = {**{f"Textiles{n}": witnesses.classes(["746.14"], []) for n in range(3)},
               **{f"Maths{n}": witnesses.classes(["516"], []) for n in range(3)}, "new": witnesses.classes(["746.1"], [])}
    assert classify_new.resembling("new", vectors, topics) == ""
    assert classify_new.resembling("new", vectors, topics, numbers=numbers) == "Textiles"


def test_a_guess_is_heard_once_more_when_its_number_comes():
    near = {f"t{n}": _axis(1, 0.01 * n) for n in range(9)}
    vectors = _described({**near, "guess": _axis(1, 0.02), "bulk": _axis(1, 0.03)})
    topics = {**_shelf("Textiles", near), "guess": {"topic": "Textiles", "auto": True}}
    judged = classify_new.reconsidered(topics, vectors, {})
    assert set(judged) == {"guess"}
    topics, numbers = {**topics, **judged}, {"guess": witnesses.classes(["746"], []), "bulk": witnesses.classes(["746"], [])}
    again = classify_new.reconsidered(topics, vectors, {}, numbers)
    assert set(again) == {"guess"}
    import set_topic
    accepted = set_topic.moved({**topics, **again}, [{"key": "bulk", "topic": "Maths", "auto": True}])
    assert classify_new.reconsidered(accepted, vectors, {}, numbers) == {}


def test_a_renamed_topics_guesses_still_wait_for_their_numbers():
    import set_topic
    topics = {"a": {"topic": "Old", "auto": True, "rule": witnesses.RULE}, "b": {"topic": "Old", "auto": True}}
    renamed = set_topic.moved(topics, [{"key": key, "topic": "New", "auto": True, "isRename": True} for key in topics])
    assert not classify_new.is_judged("a", renamed["a"], {"a": {"74"}}) and classify_new.is_judged("a", renamed["a"], {})
    assert not classify_new.is_judged("b", renamed["b"], {})


def test_a_book_that_comes_back_to_its_shelf_was_never_elsewhere():
    before = classify_new.judged_entry({"topic": "Type", "auto": True}, "Graphics", False)
    assert (before["topic"], before["was"]) == ("Graphics", "Type")
    assert classify_new.judged_entry(before, "Textiles", True)["was"] == "Type"
    assert "was" not in classify_new.judged_entry(before, "Type", True)


def test_near_and_distant_shelves_of_congress_are_not_the_same():
    assert not witnesses.classes([], ["NK-0074"]) & witnesses.classes([], ["NK-0745"]) - {"NK"}


def test_the_app_is_told_what_to_ask_and_what_was_learnt():
    folder = Path(tempfile.mkdtemp())
    saved = catalogue.CATALOGUE, catalogue.current_db, catalogue.PAPERS
    db = folder / "index.db"
    con = sqlite3.connect(db)
    con.execute("CREATE TABLE books(id INTEGER, key TEXT, title TEXT, author TEXT, pages INTEGER)")
    con.execute("CREATE TABLE pages(id INTEGER, z BLOB)")
    con.executemany("INSERT INTO books VALUES(?, ?, ?, ?, 200)", [(1, "a", "Modern Type", "Jan Dow"), (2, "p", "A Paper", "Ann Roe")])
    con.commit()
    con.close()
    (folder / "papers.json").write_text('{"papers": [{"book": 2, "sure": true}]}')
    catalogue.CATALOGUE, catalogue.current_db, catalogue.PAPERS = folder / "c.json", lambda: db, folder / "papers.json"
    try:
        told = catalogue.step([])
        assert [q["keys"] for q in told["questions"]] == [["a"]] and told["left"] == 1 and not told["ready"]  # a paper is in no such catalogue
        assert catalogue.numbers_in_use() == {}
        done = catalogue.step([_answer(told["questions"][0], _doc("Modern Type", "Jan Dow", ddc=("686.22",)))])
        assert done == {"questions": [], "left": 0, "learnt": 1, "ready": True}
        assert set(catalogue.load()) == {"a"}
        assert catalogue.numbers_in_use() == {"a": witnesses.classes(["686.22"], [])}
        catalogue.CATALOGUE.write_text("{half")
        assert catalogue.load() == {}
    finally:
        catalogue.CATALOGUE, catalogue.current_db, catalogue.PAPERS = saved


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
