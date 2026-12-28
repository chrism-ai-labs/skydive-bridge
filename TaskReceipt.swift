// Read the result for one prompt only. Skydive's local schema is version-specific.
import AppKit
import Foundation
import SQLite3

struct BridgeError: Error {
    let reason: String
    init(_ reason: String) { self.reason = reason }
}

func taskText(_ task: String, reference: String) -> String {
    // A fixed, simple initial character also makes the editor focus check independent of user text.
    "Please do this on my Mac: " + task +
    " Finish silently. Set this Skydive task's title to OK <answer> " + reference +
    " replacing <answer> with the short one-line result, or NO <reason> " + reference + " if blocked."
}

struct Receipt {
    let blocked: Bool
    let answer: String

    init?(_ title: String, reference: String) {
        let end = " " + reference
        guard reference.count == 10, title.hasSuffix(end), title.hasPrefix("OK ") || title.hasPrefix("NO "),
              title.utf8.count < 8192, title.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
        let text = String(title.dropFirst(3).dropLast(end.count))
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        answer = text
        blocked = title.hasPrefix("NO ")
    }
}

final class TaskLog {
    private let db: OpaquePointer
    private var closedFile: (URL, [Int64])?
    private var boundary: Int64 = 0
    private var observed: (Int64, String)?
    private static let unavailable = BridgeError("Cannot verify the Skydive task store on this Mac.")
    private static let ambiguous = BridgeError("The matching Skydive task changed or is ambiguous.")

    private static let tasks = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/com.openai.sky.dive/Tasks")

    private static func database(in root: URL) throws -> URL {
        let dirs = (try? FileManager.default.contentsOfDirectory(atPath: root.path))?.filter {
            $0.utf8.count == 64 && $0.allSatisfy { $0.isHexDigit }
        }
        guard let dirs, dirs.count == 1 else { throw unavailable }
        let dir = root.appendingPathComponent(dirs[0])
        let file = dir.appendingPathComponent("primary.sqlite3")
        for path in [root.path, dir.path, file.path] {
            var info = stat()
            let expected = (path == root.path || path == dir.path) ? S_IFDIR : S_IFREG
            guard lstat(path, &info) == 0, info.st_uid == getuid(), info.st_mode & S_IFMT == expected
            else { throw unavailable }
        }
        return file
    }

    // After a clean quit SQLite can remove both sidecars. Only use an immutable
    // read for recovery in this state, and discard it if a writer appears.
    private static func closedStamp(_ file: URL) throws -> [Int64]? {
        var info = stat()
        var present = 0
        for suffix in ["-wal", "-shm", "-journal"] {
            if lstat(file.path + suffix, &info) != 0 {
                guard errno == ENOENT else { throw unavailable }
                continue
            }
            guard suffix != "-journal", info.st_uid == getuid(), info.st_mode & S_IFMT == S_IFREG
            else { throw unavailable }
            present += 1
        }
        if present == 2 { return nil }
        guard present == 0,
              !file.path.hasPrefix(tasks.path + "/") ||
                NSRunningApplication.runningApplications(withBundleIdentifier:"com.openai.sky.dive").isEmpty,
              lstat(file.path, &info) == 0, info.st_uid == getuid(), info.st_mode & S_IFMT == S_IFREG
        else { throw unavailable }
        return [Int64(info.st_dev), Int64(bitPattern: info.st_ino), info.st_size,
                Int64(info.st_ctimespec.tv_sec), Int64(info.st_ctimespec.tv_nsec)]
    }

    init(recover: Bool = false, root: URL = TaskLog.tasks) throws {
        var opened: OpaquePointer?
        let file = try Self.database(in: root)
        var path = file.path
        var flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_NOFOLLOW
        if let stamp = try Self.closedStamp(file) {
            guard recover else { throw Self.unavailable }
            closedFile = (file, stamp)
            path = file.absoluteString + "?mode=ro&immutable=1"
            flags |= SQLITE_OPEN_URI
        }
        guard sqlite3_open_v2(path, &opened, flags, nil) == SQLITE_OK,
              let opened else {
            sqlite3_close(opened)
            throw Self.unavailable
        }
        db = opened
        sqlite3_busy_timeout(db, 160)
        guard sqlite3_db_readonly(db, "main") == 1,
              sqlite3_exec(db, "PRAGMA query_only=ON; PRAGMA trusted_schema=OFF;", nil, nil, nil) == SQLITE_OK
        else { throw Self.unavailable }
        var statement: OpaquePointer?
        let sql = """
        SELECT coalesce(max(id), 0) FROM tasks
        HAVING (SELECT user_version FROM pragma_user_version) = 4
          AND EXISTS (SELECT 1 FROM sqlite_schema WHERE type='table' AND name='tasks')
        """
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK,
              sqlite3_step(statement) == SQLITE_ROW else { throw Self.unavailable }
        if !recover { boundary = sqlite3_column_int64(statement, 0) }
    }

    deinit { sqlite3_close(db) }

    func read(_ prompt: String) throws -> (done: Bool, title: String)? {
        let sql = """
        SELECT id, json_extract(CAST(record AS TEXT), '$.submission_id'),
               json_extract(CAST(record AS TEXT), '$.state'),
               json_extract(CAST(record AS TEXT), '$.title')
        FROM tasks
        WHERE id > ? AND json_extract(CAST(record AS TEXT), '$.source') = 'typed'
          AND json_extract(CAST(record AS TEXT), '$.request') = ? COLLATE BINARY
        LIMIT 2
        """
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK,
              sqlite3_bind_int64(stmt, 1, boundary) == SQLITE_OK,
              sqlite3_bind_text(stmt, 2, prompt, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self)) == SQLITE_OK
        else { throw Self.unavailable }
        let step = sqlite3_step(stmt)
        if step == SQLITE_BUSY { return nil }
        if step == SQLITE_DONE && observed == nil { return nil }
        guard step == SQLITE_ROW else { throw Self.ambiguous }
        func text(_ column: Int32) -> String {
            guard sqlite3_column_type(stmt, column) == SQLITE_TEXT,
                  sqlite3_column_bytes(stmt, column) <= 8192, let bytes = sqlite3_column_text(stmt, column)
            else { return "" }
            return String(decoding: UnsafeBufferPointer(start: bytes, count: Int(sqlite3_column_bytes(stmt, column))), as: UTF8.self)
        }
        let row = sqlite3_column_int64(stmt, 0)
        let submission = text(1), state = text(2), title = text(3)
        guard !submission.isEmpty, !state.isEmpty, sqlite3_step(stmt) == SQLITE_DONE else { throw Self.ambiguous }
        if let observed, observed != (row, submission) { throw Self.ambiguous }
        if let (file, stamp) = closedFile, try Self.closedStamp(file) != stamp { throw Self.unavailable }
        observed = (row, submission)
        return (state == "done", title)
    }
}
