import Foundation
import SQLite3

/// The threads Codex's own state database lists, `threads` in `state_<version>.sqlite`, and which of them it archived.
/// A compressed rollout of a thread Codex no longer lists, such as one deleted in Codex while its file stayed, or one
/// it archived, is not listed either; see `CodexAdapter`.
struct CodexThreadStates {
    private let isArchivedBySessionID: [String: Bool]

    /// Nil when Codex keeps no state database there, as an SSH host's mirror, or it can't be read as expected.
    init?(codexDirectory: URL) {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: codexDirectory.path)) ?? []
        let newest = names.compactMap { name -> (version: Int, name: String)? in
            guard name.hasPrefix("state_"), name.hasSuffix(".sqlite"),
                  let version = Int(name.dropFirst("state_".count).dropLast(".sqlite".count)) else { return nil }
            return (version, name)
        }.max { $0.version < $1.version }
        guard let newest, let database = SQLiteReading.open(codexDirectory.appendingPathComponent(newest.name)) else {
            return nil
        }
        defer { sqlite3_close(database) }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, "SELECT id, archived FROM threads", -1, &statement, nil) == SQLITE_OK else {
            return nil
        }
        defer { sqlite3_finalize(statement) }
        var states: [String: Bool] = [:]
        var stepResult = sqlite3_step(statement)
        while stepResult == SQLITE_ROW {
            if let id = sqlite3_column_text(statement, 0) {
                states[String(cString: id)] = sqlite3_column_int(statement, 1) != 0
            }
            stepResult = sqlite3_step(statement)
        }
        guard stepResult == SQLITE_DONE, !states.isEmpty else { return nil }
        isArchivedBySessionID = states
    }

    /// Codex lists the thread and has not archived it.
    func listsUnarchived(sessionID: String) -> Bool {
        isArchivedBySessionID[sessionID] == false
    }
}
