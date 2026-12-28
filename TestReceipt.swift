// Append this file to TaskReceipt.swift and pipe to swift -. No access to the live store.
func testReceipts() throws {
    let fm = FileManager.default
    // Foundation normalises /private/var to /var, a link refused by SQLITE_OPEN_NOFOLLOW.
    guard let tmp = realpath(fm.temporaryDirectory.path, nil) else { throw BridgeError("No test directory") }
    defer { free(tmp) }
    let root = URL(fileURLWithPath: String(cString: tmp)).appendingPathComponent(UUID().uuidString)
    try fm.createDirectory(at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    defer { try? fm.removeItem(at: root) }
    let profile = root.appendingPathComponent(String(repeating: "a", count: 64))
    try fm.createDirectory(at: profile, withIntermediateDirectories: false)
    let db = profile.appendingPathComponent("primary.sqlite3")
    var writer: OpaquePointer?
    guard sqlite3_open(db.path, &writer) == SQLITE_OK else { throw BridgeError("Test open") }
    defer { if let writer { sqlite3_close(writer) } }
    func exec(_ sql: String) throws {
        if sqlite3_exec(writer, sql, nil, nil, nil) != SQLITE_OK { throw BridgeError("Test SQL failed") }
    }
    func check(_ ok: Bool, line: Int = #line) throws {
        if !ok { throw BridgeError("Failed at line \(line)") }
    }
    func mustReject(_ tryRead: () throws -> Void, line: Int = #line) throws {
        do { try tryRead() }
        catch is BridgeError { return }
        throw BridgeError("Unsafe match accepted at line \(line)")
    }
    try exec("""
    PRAGMA journal_mode=WAL;
    PRAGMA user_version=4;
    CREATE TABLE tasks (id INTEGER PRIMARY KEY, record BLOB);
    INSERT INTO tasks VALUES (1, '{"source":"typed","request":"original","submission_id":"1","state":"done","title":"OK old 123456789a"}');
    """)
    var persist: Int32 = 0
    try check(sqlite3_file_control(writer, "main", SQLITE_FCNTL_PERSIST_WAL, &persist) == SQLITE_OK)
    try check(sqlite3_close(writer) == SQLITE_OK)
    writer = nil
    let closed = try TaskLog(recover:true, root:root)
    let saved = try closed.read("original")
    try check(saved?.title == "OK old 123456789a")
    let afterRead = try fm.contentsOfDirectory(atPath:profile.path)
    try check(afterRead == ["primary.sqlite3"])
    try mustReject { _ = try TaskLog(root:root) }
    guard sqlite3_open(db.path, &writer) == SQLITE_OK else { throw BridgeError("Test reopen") }
    try exec("UPDATE tasks SET record=record")
    try mustReject { _ = try closed.read("original") }
    let live = try TaskLog(root: root)
    let old = try live.read("original")
    try check(old == nil)
    let recovered = try TaskLog(recover: true, root: root).read("original")
    try check(recovered?.title == "OK old 123456789a")
    try exec("""
    INSERT INTO tasks VALUES (2, '{"source":"voice","request":"original","submission_id":"2","state":"done","title":"OK ignored 123456789a"}');
    INSERT INTO tasks VALUES (3, '{"source":"typed","request":"Original","submission_id":"3","state":"done","title":"OK ignored 123456789a"}');
    """)
    let unrelated = try live.read("original")
    try check(unrelated == nil)
    try exec("""
    INSERT INTO tasks VALUES (4, '{"source":"typed","request":"original","submission_id":"4","state":"running","title":"OK early 123456789a"}');
    """)
    let pending = try live.read("original")
    try check(pending?.done == false)
    try exec("UPDATE tasks SET record=json_set(record,'$.state','done','$.title','OK fresh 123456789a') WHERE id=4")
    let result = try live.read("original")
    let ref = "123456789a"
    try check(result?.done == true && Receipt(result!.title, reference:ref)?.answer == "fresh")
    try check(Receipt("NO blocked 123456789a", reference:ref)?.blocked == true)
    for invalid in ["OK wrong abcdef0123", "OK  123456789a", "OK x\ny 123456789a", "OK old 123456789a extra"] {
        try check(Receipt(invalid, reference:ref) == nil)
    }
    try mustReject { _ = try TaskLog(recover:true, root:root).read("original") }
    try exec("UPDATE tasks SET record=json_set(record,'$.submission_id','different') WHERE id=4")
    try mustReject { _ = try live.read("original") }
    try exec("PRAGMA user_version=5")
    try mustReject { _ = try TaskLog(root:root) }
    try exec("PRAGMA user_version=4")
    try fm.createDirectory(at:root.appendingPathComponent(String(repeating:"b",count:64)), withIntermediateDirectories:false)
    try mustReject { _ = try TaskLog(root:root) }
    print("PASS: freshness, exact typed request, progress, reference, closed and live recovery, concurrent reopen, duplicates, changed submission, schema and profile")
}
do { try testReceipts() }
catch { print("Receipt tests failed", error); exit(1) }
