/// The index as Engine/build_index.py lays it out; what each table is for is written there. The app reads it, and so
/// does AnaZetesis: a change here is a change in all of them, and a new version.
enum IndexSchema {
    static let version: Int64 = 3
    /// A page's id is its book's, moved up by so many bits, and its place in the book.
    static let pageBits: Int64 = 17
    static let maxPages = 1 << pageBits
    static let bookFields = ["title", "author", "topic", "tags", "auto_topic", "files", "md", "folder", "extra_folders", "images"]

    private static let words = "tokenize='unicode61 remove_diacritics 2'"
    private static let searched = "title, author, topic, tags, key"
    private static let new = "fold(new.title), fold(new.author), fold(new.topic), fold(new.tags), fold(new.key)"
    private static let old = "fold(old.title), fold(old.author), fold(old.topic), fold(old.tags), fold(old.key)"

    static let vectors = """
        CREATE TABLE IF NOT EXISTS vectors(id INTEGER PRIMARY KEY, v BLOB NOT NULL);
        CREATE TABLE IF NOT EXISTS embedded(book INTEGER PRIMARY KEY, stamp TEXT NOT NULL, model TEXT NOT NULL);
        """

    static let tables = """
        CREATE TABLE books(id INTEGER PRIMARY KEY AUTOINCREMENT, key TEXT UNIQUE NOT NULL,
            title TEXT, author TEXT, topic TEXT, tags TEXT, auto_topic INTEGER,
            files TEXT, md TEXT, folder TEXT, extra_folders TEXT, images INTEGER,
            pages INTEGER, added REAL, text_stamp TEXT);
        CREATE VIRTUAL TABLE meta_fts USING fts5(\(searched), content='books', content_rowid='id', \(words));
        CREATE TRIGGER books_ai AFTER INSERT ON books BEGIN
            INSERT INTO meta_fts(rowid, \(searched))
            VALUES (new.id, \(new));
        END;
        CREATE TRIGGER books_ad AFTER DELETE ON books BEGIN
            INSERT INTO meta_fts(meta_fts, rowid, \(searched))
            VALUES ('delete', old.id, \(old));
        END;
        CREATE TRIGGER books_au AFTER UPDATE OF \(searched) ON books BEGIN
            INSERT INTO meta_fts(meta_fts, rowid, \(searched))
            VALUES ('delete', old.id, \(old));
            INSERT INTO meta_fts(rowid, \(searched))
            VALUES (new.id, \(new));
        END;
        CREATE TABLE pages(id INTEGER PRIMARY KEY, src TEXT, page INTEGER, images TEXT, z BLOB);
        CREATE VIEW pages_text AS SELECT id, unz(z) AS text FROM pages;
        CREATE VIRTUAL TABLE pages_fts USING fts5(text, content='pages_text', content_rowid='id', \(words), prefix='3');
        CREATE TABLE info(name TEXT PRIMARY KEY, value);
        """ + "\n" + vectors

    /// The ids that the pages of a book may have.
    static func pages(of book: Int64) -> ClosedRange<Int64> {
        let first = book << pageBits
        return first...(first | Int64(maxPages - 1))
    }
}
