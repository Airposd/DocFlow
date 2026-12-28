import Foundation
import SQLite3

package struct Problem: LocalizedError {
    package let message: String
    let nameConflict: Bool
    package init(_ message: String, nameConflict: Bool = false) {
        self.message = message
        self.nameConflict = nameConflict
    }
    package var errorDescription: String? { message }
}

// One connection, owned by the engine. Each change to a move's status is a separate commit.
package final class Store {
    private let db: OpaquePointer
    private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    package init(url: URL) throws {
        var ptr: OpaquePointer?
        guard sqlite3_open_v2(url.path, &ptr, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK, let ptr else {
            sqlite3_close(ptr)
            throw Problem("Could not open DocFlow history.")
        }
        db = ptr
        sqlite3_busy_timeout(db, 1500)
        let sql = """
        PRAGMA synchronous=FULL;
        CREATE TABLE IF NOT EXISTS records (
          kind TEXT NOT NULL, id TEXT NOT NULL, body BLOB NOT NULL, PRIMARY KEY(kind, id)
        );
        """
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else {
            throw Problem("Could not initialise DocFlow history.")
        }
    }
    deinit { sqlite3_close(db) }

    private func query(_ sql: String, _ kind: String, id: String? = nil, data: Data? = nil) throws -> [Data] {
        var raw: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &raw, nil) == SQLITE_OK, let stmt = raw else { throw databaseError() }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_text(stmt, 1, kind, -1, transient)
        if let id { sqlite3_bind_text(stmt, 2, id, -1, transient) }
        if let data {
            _ = data.withUnsafeBytes { sqlite3_bind_blob(stmt, 3, $0.baseAddress, Int32($0.count), transient) }
        }
        var rows: [Data] = []
        while true {
            switch sqlite3_step(stmt) {
            case SQLITE_ROW:
                guard let bytes = sqlite3_column_blob(stmt, 0) else { throw databaseError() }
                rows.append(Data(bytes: bytes, count: Int(sqlite3_column_bytes(stmt, 0))))
            case SQLITE_DONE: return rows
            default: throw databaseError()
            }
        }
    }

    private func databaseError() -> Problem {
        Problem("History unavailable. " + String(cString: sqlite3_errmsg(db)))
    }

    package func save<T: Encodable>(_ value: T, kind: String, id: String = "main") throws {
        _ = try query("INSERT OR REPLACE INTO records VALUES(?,?,?)", kind, id: id, data: JSONEncoder().encode(value))
    }

    package func load<T: Decodable>(_ type: T.Type, kind: String, id: String = "main") throws -> T? {
        try query("SELECT body FROM records WHERE kind=? AND id=?", kind, id: id).first.map {
            try JSONDecoder().decode(type, from: $0)
        }
    }

    package func all<T: Decodable>(_ type: T.Type, kind: String) throws -> [T] {
        try query("SELECT body FROM records WHERE kind=? ORDER BY rowid DESC", kind).map {
            try JSONDecoder().decode(type, from: $0)
        }
    }
}
