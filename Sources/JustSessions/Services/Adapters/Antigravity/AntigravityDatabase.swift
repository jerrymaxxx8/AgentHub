import Foundation
import SQLite3

enum AntigravityDatabase {
    static func open(_ file: URL, writable: Bool = false) throws -> OpaquePointer {
        if !writable {
            guard let database = openForReading(file) else { throw AntigravityDatabaseError.unreadable }
            return database
        }
        guard let database = SQLiteReading.connection(to: file.path, flags: SQLITE_OPEN_READWRITE) else {
            throw AntigravityDatabaseError.unreadable
        }
        return database
    }

    /// Also an idle conversation's file: Antigravity keeps its databases in WAL mode and closes a conversation's once it
    /// is idle, which removes its `-wal` and `-shm`; see `SQLiteReading.open`. Antigravity reads its own files the same
    /// way.
    static func openForReading(_ file: URL) -> OpaquePointer? {
        SQLiteReading.open(file)
    }

    static func execute(_ sql: String, in database: OpaquePointer) throws {
        guard sqlite3_exec(database, sql, nil, nil, nil) == SQLITE_OK else {
            throw AntigravityDatabaseError.unreadable
        }
    }

    static func blob(_ statement: OpaquePointer, column: Int32) -> Data? {
        guard let bytes = sqlite3_column_blob(statement, column) else { return nil }
        return Data(bytes: bytes, count: Int(sqlite3_column_bytes(statement, column)))
    }
}

enum AntigravityDatabaseError: LocalizedError {
    case unreadable

    var errorDescription: String? {
        "The Antigravity conversation database could not be read or updated. Close its CLI and try again."
    }
}
