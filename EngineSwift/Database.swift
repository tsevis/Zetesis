import Foundation
import SQLite3
import zlib

struct DatabaseError: LocalizedError {
    let code: Int32, message: String
    var errorDescription: String? { "the index: \(message)" }

    /// The file is no index, or no longer one. Any other error says nothing of what the file holds.
    var isDamaged: Bool { [SQLITE_CORRUPT, SQLITE_NOTADB].contains(code & 0xFF) }
    /// Something the statement names is not in the file.
    var isUnknownName: Bool { code & 0xFF == SQLITE_ERROR }
}

/// A value in a row. Text is compared by its bytes, as SQLite compares it.
enum DatabaseValue: Equatable {
    case null, integer(Int64), real(Double), text(ExactText), blob(Data)

    static func string(_ text: String?) -> DatabaseValue { text.map { .text(ExactText($0)) } ?? .null }

    /// As Python's json has it.
    var json: JSONValue {
        switch self {
        case .integer(let value): .number(value)
        case .real(let value): .double(value)
        case .text(let text): .text(text)
        case .null, .blob: .null
        }
    }
    var integer: Int64? { if case .integer(let value) = self { value } else { nil } }
    var string: String? { if case .text(let value) = self { value.string } else { nil } }
}

/// A connection to an index, for one thread. Every one that reads or writes page text needs the functions unz and fold,
/// which the index's own triggers and views call (Engine/build_index.py).
final class Database {
    private static let busyMilliseconds: Int32 = 5000
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    private let db: OpaquePointer
    private var statements: [String: OpaquePointer] = [:]

    /// Read-write even for one who only reads: the index is in WAL mode, and a read-only connection cannot open it once
    /// the -wal and -shm files are gone.
    init(_ path: PosixPath, creating: Bool = false) throws {
        var handle: OpaquePointer?
        let status = sqlite3_open_v2(path.text, &handle, SQLITE_OPEN_READWRITE | SQLITE_OPEN_NOMUTEX | (creating ? SQLITE_OPEN_CREATE : 0), nil)
        guard status == SQLITE_OK, let handle else {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "it cannot be opened"
            sqlite3_close(handle)
            throw DatabaseError(code: status, message: message)
        }
        db = handle
        sqlite3_busy_timeout(db, Self.busyMilliseconds)
        try addFunction("unz", unpackValue)
        try addFunction("fold", foldValue)
    }

    deinit {
        for statement in statements.values { sqlite3_finalize(statement) }
        sqlite3_close_v2(db)
    }

    var lastID: Int64 { sqlite3_last_insert_rowid(db) }

    /// Runs statements that take and give nothing.
    func script(_ sql: String) throws { try check(sqlite3_exec(db, sql, nil, nil, nil)) }

    /// Runs one statement and returns its rows.
    @discardableResult
    func run(_ sql: String, _ values: [DatabaseValue] = []) throws -> [[DatabaseValue]] {
        let statement = try prepared(sql)
        defer {
            sqlite3_reset(statement)
            sqlite3_clear_bindings(statement)
        }
        for (n, value) in values.enumerated() { try check(bind(value, to: statement, at: Int32(n + 1))) }
        var rows: [[DatabaseValue]] = []
        while true {
            let status = sqlite3_step(statement)
            if status == SQLITE_DONE { return rows }
            guard status == SQLITE_ROW else { throw error(status) }
            rows.append((0..<sqlite3_column_count(statement)).map { column($0, of: statement) })
        }
    }

    /// Does the work in one transaction, or none of it.
    func transaction(_ work: () throws -> Void) throws {
        try script("BEGIN IMMEDIATE")
        do {
            try work()
            try script("COMMIT")
        } catch {
            _ = try? script("ROLLBACK")
            throw error
        }
    }

    // MARK: SQLite

    private func error(_ status: Int32) -> DatabaseError { DatabaseError(code: status, message: String(cString: sqlite3_errmsg(db))) }

    private func check(_ status: Int32) throws { if status != SQLITE_OK { throw error(status) } }

    private func prepared(_ sql: String) throws -> OpaquePointer {
        if let known = statements[sql] { return known }
        var statement: OpaquePointer?
        try check(sqlite3_prepare_v2(db, sql, -1, &statement, nil))
        guard let statement else { throw DatabaseError(code: SQLITE_MISUSE, message: "an empty statement") }
        statements[sql] = statement
        return statement
    }

    private func bind(_ value: DatabaseValue, to statement: OpaquePointer, at n: Int32) -> Int32 {
        switch value {
        case .null: return sqlite3_bind_null(statement, n)
        case .integer(let value): return sqlite3_bind_int64(statement, n, value)
        case .real(let value): return sqlite3_bind_double(statement, n, value)
        case .text(let value):
            // With its length: a page may hold a zero.
            var text = value.string
            return text.withUTF8 { bytes in
                sqlite3_bind_text(statement, n, UnsafeRawPointer(bytes.baseAddress)?.assumingMemoryBound(to: CChar.self) ?? emptyText,
                                  Int32(bytes.count), Self.transient)
            }
        case .blob(let value):
            return value.withUnsafeBytes { sqlite3_bind_blob(statement, n, $0.baseAddress, Int32($0.count), Self.transient) }
        }
    }

    private func column(_ n: Int32, of statement: OpaquePointer) -> DatabaseValue {
        switch sqlite3_column_type(statement, n) {
        case SQLITE_INTEGER: return .integer(sqlite3_column_int64(statement, n))
        case SQLITE_FLOAT: return .real(sqlite3_column_double(statement, n))
        case SQLITE_TEXT:
            let start = sqlite3_column_text(statement, n), count = Int(sqlite3_column_bytes(statement, n))
            return .string(String(decoding: UnsafeBufferPointer(start: start, count: count), as: UTF8.self))
        case SQLITE_BLOB:
            guard let start = sqlite3_column_blob(statement, n) else { return .blob(Data()) }
            return .blob(Data(bytes: start, count: Int(sqlite3_column_bytes(statement, n))))
        default: return .null
        }
    }

    private typealias Function = @convention(c) (OpaquePointer?, Int32, UnsafeMutablePointer<OpaquePointer?>?) -> Void

    private func addFunction(_ name: String, _ function: Function) throws {
        try check(sqlite3_create_function_v2(db, name, 1, SQLITE_UTF8 | SQLITE_DETERMINISTIC, nil, function, nil, nil, nil))
    }

    fileprivate static func give(_ text: String, to context: OpaquePointer?) {
        var text = text
        text.withUTF8 { bytes in
            sqlite3_result_text(context, UnsafeRawPointer(bytes.baseAddress)?.assumingMemoryBound(to: CChar.self) ?? emptyText, Int32(bytes.count), transient)
        }
    }
}

/// What an empty string points at: a null pointer would be NULL to SQLite.
private nonisolated(unsafe) let emptyText = UnsafePointer(strdup("")!)

private func foldValue(_ context: OpaquePointer?, _: Int32, _ values: UnsafeMutablePointer<OpaquePointer?>?) {
    guard let value = values?[0], sqlite3_value_type(value) != SQLITE_NULL, let start = sqlite3_value_text(value) else {
        sqlite3_result_null(context)
        return
    }
    let text = String(decoding: UnsafeBufferPointer(start: start, count: Int(sqlite3_value_bytes(value))), as: UTF8.self)
    Database.give(text.folded, to: context)
}

private func unpackValue(_ context: OpaquePointer?, _: Int32, _ values: UnsafeMutablePointer<OpaquePointer?>?) {
    guard let value = values?[0], sqlite3_value_type(value) != SQLITE_NULL else {
        sqlite3_result_null(context)
        return
    }
    // An empty blob has no address.
    let packed = sqlite3_value_blob(value).map { Data(bytes: $0, count: Int(sqlite3_value_bytes(value))) } ?? Data()
    guard let text = PackedText.unpack(packed) else {
        sqlite3_result_error(context, "unz: corrupt page text", -1)
        return
    }
    Database.give(text, to: context)
}

/// Text packed as Python's zlib packs it: the index keeps its pages without the wrapping, the report what it read with it.
enum PackedText {
    enum Kind { case raw, zlib }

    private static let level: Int32 = 6, memory: Int32 = 8, chunk = 1 << 16
    private static let size = Int32(MemoryLayout<z_stream>.size)

    static func pack(_ text: String, as kind: Kind = .raw) -> Data {
        var stream = z_stream(), bytes = Array(text.utf8)
        guard deflateInit2_(&stream, level, Z_DEFLATED, kind == .raw ? -MAX_WBITS : MAX_WBITS, memory, Z_DEFAULT_STRATEGY, ZLIB_VERSION, size) == Z_OK else {
            fatalError("zlib has no memory")
        }
        defer { deflateEnd(&stream) }
        var out = [UInt8](repeating: 0, count: Int(deflateBound(&stream, uLong(bytes.count))))
        bytes.withUnsafeMutableBufferPointer { from in
            out.withUnsafeMutableBufferPointer { to in
                (stream.next_in, stream.avail_in) = (from.baseAddress, uInt(from.count))
                (stream.next_out, stream.avail_out) = (to.baseAddress, uInt(to.count))
                deflate(&stream, Z_FINISH)  // in one step: the room is as large as it can need
            }
        }
        return Data(out.prefix(Int(stream.total_out)))
    }

    static func unpack(_ packed: Data, as kind: Kind = .raw) -> String? {
        var stream = z_stream(), bytes = [UInt8](packed), out: [UInt8] = [], status = Z_OK
        guard inflateInit2_(&stream, kind == .raw ? -MAX_WBITS : MAX_WBITS, ZLIB_VERSION, size) == Z_OK else { return nil }
        defer { inflateEnd(&stream) }
        var room = [UInt8](repeating: 0, count: chunk)
        bytes.withUnsafeMutableBufferPointer { from in
            (stream.next_in, stream.avail_in) = (from.baseAddress, uInt(from.count))
            while status == Z_OK {
                let made = room.withUnsafeMutableBufferPointer { to in
                    (stream.next_out, stream.avail_out) = (to.baseAddress, uInt(to.count))
                    status = inflate(&stream, Z_NO_FLUSH)
                    return to.count - Int(stream.avail_out)
                }
                out += room.prefix(made)
            }
        }
        return status == Z_STREAM_END ? String(validating: out, as: UTF8.self) : nil
    }
}
