import Foundation
import SQLite3

/// Read-only connections to another tool's SQLite file.
enum SQLiteReading {
    /// A read-only connection that can read the file, or nil.
    ///
    /// A tool that keeps its database in WAL mode removes the `-wal` and `-shm` files beside it when its last connection
    /// closes, as Antigravity does once a conversation is idle. A read-only connection cannot create `-shm` again, so
    /// every query on such a file fails with SQLITE_CANTOPEN. With no `-wal` file the main file holds every committed
    /// change, so it is then read as immutable, which takes no locks and writes nothing beside it.
    static func open(_ file: URL) -> OpaquePointer? {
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

    static func connection(to filename: String, flags: Int32) -> OpaquePointer? {
        var database: OpaquePointer?
        guard sqlite3_open_v2(filename, &database, flags, nil) == SQLITE_OK, let database else {
            if let database { sqlite3_close(database) }
            return nil
        }
        // A read that starts while the tool commits waits for it instead of failing.
        sqlite3_busy_timeout(database, 2_000)
        return database
    }

    /// Reading the schema is the first thing that needs `-shm` in WAL mode, and the lock in rollback-journal mode.
    private static func canRead(_ database: OpaquePointer) -> Bool {
        sqlite3_exec(database, "SELECT count(*) FROM sqlite_master", nil, nil, nil) == SQLITE_OK
    }
}
