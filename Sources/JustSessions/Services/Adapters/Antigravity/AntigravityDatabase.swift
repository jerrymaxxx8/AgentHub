import Foundation
import SQLite3

enum AntigravityDatabase {
    static func open(_ file: URL, writable: Bool = false) throws -> OpaquePointer {
        if !writable {
            guard let database = openForReading(file) else { throw AntigravityDatabaseError.unreadable }
            return database
        }
        guard let database = connection(to: file.path, flags: SQLITE_OPEN_READWRITE) else {
            throw AntigravityDatabaseError.unreadable
        }
        return database
    }

    /// A read-only connection that can read the file, or nil.
    ///
    /// Antigravity keeps its databases in WAL mode and closes a conversation's once it is idle, which removes the
    /// `-wal` and `-shm` files beside it. A read-only connection cannot create `-shm` again, so every query on such a
    /// file fails with SQLITE_CANTOPEN, and an idle conversation would drop out of the sidebar. With no `-wal` file the
    /// main file holds every committed change, so it is then read as immutable, which takes no locks and writes nothing
    /// beside it. Antigravity reads its own files the same way.
    static func openForReading(_ file: URL) -> OpaquePointer? {
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        if let database = connection(to: file.path, flags: SQLITE_OPEN_READONLY) {
            if canRead(database) { return database }
            sqlite3_close(database)
        }
        guard !FileManager.default.fileExists(atPath: file.path + "-wal"),
              let database = connection(
                  to: file.standardizedFileURL.absoluteString + "?immutable=1",
                  flags: SQLITE_OPEN_READONLY | SQLITE_OPEN_URI
              ) else { return nil }
        if canRead(database) { return database }
        sqlite3_close(database)
        return nil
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

    private static func connection(to filename: String, flags: Int32) -> OpaquePointer? {
        var database: OpaquePointer?
        guard sqlite3_open_v2(filename, &database, flags, nil) == SQLITE_OK, let database else {
            if let database { sqlite3_close(database) }
            return nil
        }
        // A read that starts while the CLI commits waits for it instead of failing.
        sqlite3_busy_timeout(database, 2_000)
        return database
    }

    /// Reading the schema is the first thing that needs `-shm` in WAL mode, and the lock in rollback-journal mode.
    private static func canRead(_ database: OpaquePointer) -> Bool {
        sqlite3_exec(database, "SELECT count(*) FROM sqlite_master", nil, nil, nil) == SQLITE_OK
    }
}

enum AntigravityDatabaseError: LocalizedError {
    case unreadable

    var errorDescription: String? {
        "The Antigravity conversation database could not be read or updated. Close its CLI and try again."
    }
}
