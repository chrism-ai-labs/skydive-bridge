import Security

let skyID = "com.openai.sky.dive"
func skyApp() -> NSRunningApplication? {
    NSRunningApplication.runningApplications(withBundleIdentifier: skyID).first
}
// SSH disconnects must not abandon a running, metered session. Handle termination
// on the main run loop so the same cleanup runs as on a normal timeout.
private var interrupted = false
private var watchingInput = false
private var signals: [DispatchSourceSignal] = []
func watchConnection() {
    watchingInput = true
    for number in [SIGHUP, SIGTERM, SIGINT] {
        signal(number, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
        source.setEventHandler { interrupted = true }
        source.resume()
        signals.append(source)
    }
}
func desktopAvailable() -> Bool {
    if watchingInput {
        // After the source line, stdin is silent until Stop, cancellation or disconnect.
        var input = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
        if poll(&input, 1, 0) != 0 { interrupted = true }
    }
    guard !interrupted, let session = CGSessionCopyCurrentDictionary() as? [String: Any],
          session["kCGSSessionOnConsoleKey"] as? Bool == true,
          session["CGSSessionScreenIsLocked"] as? Bool != true,
          let active = NSWorkspace.shared.frontmostApplication else { return false }
    return active.bundleIdentifier != "com.apple.loginwindow" && active.localizedName != "loginwindow"
}
func typingMode() -> Bool {
    UserDefaults(suiteName: skyID)?.string(forKey: "skydive.launcherInput") == "text"
}
func openAISigned(_ url: URL, _ bundle: String) -> Bool {
    var code: SecStaticCode?
    var requirement: SecRequirement?
    let rule = "anchor apple generic and identifier \"\(bundle)\" and certificate leaf[subject.OU] = \"2DC432GLL2\""
    guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code,
          SecRequirementCreateWithString(rule as CFString, [], &requirement) == errSecSuccess,
          let requirement else { return false }
    return SecStaticCodeCheckValidity(code, SecCSFlags(rawValue: kSecCSBasicValidateOnly), requirement) == errSecSuccess
}
func now() -> Double { ProcessInfo.processInfo.systemUptime }
func pause(_ seconds: Double) { RunLoop.current.run(until: Date(timeIntervalSinceNow: seconds)) }
@discardableResult
func observe(_ seconds: Double, _ check: () -> Bool) -> Bool {
    let limit = now() + seconds
    repeat {
        if check() { return true }
        pause(0.055)
    } while now() < limit
    return check()
}

// All key events are addressed to this process. Nothing is posted to the desktop.
final class Session {
    private let target: NSRunningApplication
    private let root: AXUIElement
    private let prompt: String
    private(set) var submitted = false
    private let limit: Double

    // ChatGPT can pre-launch a windowless process between jobs. Never take
    // over a visible panel, a hidden window or an unverified activity state.
    static func idleBackground(_ app: NSRunningApplication) -> Bool {
        guard let bundle = app.bundleURL, openAISigned(bundle, skyID),
              !app.isActive, !app.isHidden, !app.isTerminated else { return false }
        let handle = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(handle, 0.55)
        guard let windows = ax(handle, "Windows") as? [AXUIElement], windows.isEmpty,
              let stop = item(handle, "Stop Skydive"), let voice = item(handle, "Start Voice")
        else { return false }
        return ax(stop, "Enabled") as? Bool == false && ax(voice, "Enabled") as? Bool == true
    }

    init(_ text: String, seconds: Double) throws {
        guard desktopAvailable(), typingMode(), CGPreflightPostEventAccess() else {
            throw BridgeError("An unlocked Mac, Skydive typing mode and Accessibility are required.")
        }
        prompt = text
        limit = now() + seconds
        let url = URL(string: "codex://skydive")!
        let existing = NSRunningApplication.runningApplications(withBundleIdentifier: skyID)
        guard existing.isEmpty || (existing.count == 1 && Self.idleBackground(existing[0])) else {
            throw BridgeError("Skydive may already be in use. I left the existing session alone.")
        }
        guard let handler = NSWorkspace.shared.urlForApplication(toOpen: url),
              openAISigned(handler, "com.openai.codex"), desktopAvailable(), NSWorkspace.shared.open(url) else {
            throw BridgeError("Cannot launch Skydive through the signed ChatGPT app.")
        }
        // As soon as a signed process exists, retain it for cleanup. No fallible
        // session setup (including opening the result database) precedes ownership.
        var signed: NSRunningApplication?
        observe(10) {
            if let running = skyApp(), let bundle = running.bundleURL, openAISigned(bundle, skyID) {
                signed = running
                return true
            }
            return false
        }
        guard let running = signed else {
            throw BridgeError("No signed Skydive process found. No keys sent. Check the Mac before retrying.")
        }
        target = running
        root = AXUIElementCreateApplication(running.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.55)
    }

    private static func item(_ root: AXUIElement, _ label: String) -> AXUIElement? {
        guard let bar = kids(root).first(where: { str($0, "Role") == "AXMenuBar" }) else { return nil }
        return find(bar) { str($0, "Role") == "AXMenuItem" && str($0, "Title") == label }
    }
    private func enabled(_ label: String) -> Bool? {
        Self.item(root, label).flatMap { ax($0, "Enabled") as? Bool }
    }
    private func foreground() -> Bool {
        !target.isTerminated && NSWorkspace.shared.frontmostApplication?.processIdentifier == target.processIdentifier
    }
    private func key(_ code: CGKeyCode, text: String? = nil, flags: CGEventFlags = []) throws {
        guard foreground(), desktopAvailable(), now() < limit,
              let down = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: false) else {
            throw BridgeError("Skydive lost focus. No key sent.")
        }
        let pid = target.processIdentifier
        for event in [down, up] {
            event.flags = flags
            if let text {
                let units = Array(text.utf16)
                event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            }
            event.postToPid(pid)
            usleep(55000)
        }
    }

    func send() throws -> TaskLog {
        guard !submitted, observe(7, { control("Instructions") != nil }),
              let window = panel(), let field = control("Instructions"),
              str(field,"Role") == "AXTextArea", control("Speak to Skydive") != nil,
              ax(field,"Value") as? String == "", enabled("Stop Skydive") == false,
              enabled("Start Voice") == true, control("Working") == nil else {
            throw BridgeError("Skydive is busy or has a draft, usage notice or incompatible controls.")
        }
        let log = try TaskLog()
        func matches() -> Bool { ax(field, "Value") as? String == prompt }
        func focused() -> Bool {
            guard foreground(), ax(field,"Focused") as? Bool == true,
                  let editor = ax(root,"FocusedUIElement"), let keyWindow = ax(root,"FocusedWindow")
            else { return false }
            return CFEqual(editor,field) && CFEqual(keyWindow,window)
        }
        guard desktopAvailable(), ax(field,"Value") as? String == "",
              AXUIElementSetAttributeValue(field,"AXSelectedText" as CFString,prompt as CFString) == .success,
              observe(0.7, matches) else { throw BridgeError("Could not verify the Skydive draft.") }
        pause(0.22)
        // A caret in this non-activating panel does not imply keyboard focus.
        // Reactivate, then replace the first character with itself to engage the editor.
        for _ in 0..<2 {
            guard matches(), desktopAvailable(), !target.isTerminated else { break }
            if !foreground() {
                _ = target.activate(options: [])
                observe(0.65, foreground)
                pause(0.12)
            }
            if !focused() {
                _ = target.hide()
                observe(0.4) { target.isHidden }
                pause(0.11)
                _ = target.activate(options: [])
                observe(1, foreground)
                if target.isHidden { _ = target.unhide() }
                pause(0.22)
            }
            guard foreground(), matches(), let current = control("Instructions"), CFEqual(field,current) else { break }
            if !focused() {
                _ = AXUIElementPerformAction(window, "AXRaise" as CFString)
                _ = AXUIElementSetAttributeValue(field, "AXFocused" as CFString, kCFBooleanTrue)
                observe(0.4, focused)
            }
            let head = String(prompt.prefix(1))
            var first = CFRange(location: 0, length: head.utf16.count)
            guard let range = AXValueCreate(.cfRange, &first), matches(),
                  AXUIElementSetAttributeValue(field,"AXSelectedTextRange" as CFString,range) == .success,
                  observe(0.25, { str(field,"SelectedText") == head }), matches() else { break }
            try key(0, text: head)
            if observe(1.2, { focused() && matches() }) { break }
        }
        let changed = BridgeError("Editor focus or text could not be verified. No Return sent.")
        guard focused(), matches() else { throw changed }
        try key(0, flags: .maskCommand)
        guard observe(0.6, { ax(field,"SelectedText") as? String == prompt }), focused() else { throw changed }
        try key(124)
        guard observe(0.6, { ax(field,"SelectedText") as? String == "" }),
              observe(1.6, { enabled("Stop Skydive") == false }), enabled("Start Voice") == true,
              control("Working") == nil, let current = control("Instructions"), CFEqual(field,current),
              focused(), matches() else { throw changed }
        try key(36, text: "\r")
        submitted = true
        return log
    }

    func result(in log: TaskLog, reference: String) throws -> Receipt {
        var doneAt: Double?
        while now() < limit {
            if let record = try log.read(prompt), record.done {
                if let answer = Receipt(record.title, reference: reference) { return answer }
                if let doneAt, now() - doneAt > 1.2 { break }
                if doneAt == nil { doneAt = now() }
            }
            guard !target.isTerminated, desktopAvailable() else { break }
            pause(0.22)
        }
        throw BridgeError("Return sent once. No completed reply with this reference. Check the outcome before retrying.")
    }

    // Close only the process we used. Never discard a different draft.
    func close() -> Bool {
        if target.isTerminated { return true }
        guard skyApp()?.processIdentifier == target.processIdentifier else { return false }
        func otherDraft() -> Bool {
            guard let field = control("Instructions"), let value = ax(field,"Value") as? String else { return false }
            return !value.isEmpty && value != prompt
        }
        guard !otherDraft() else { return false }
        if !submitted && enabled("Stop Skydive") == true { return false }
        if submitted, enabled("Stop Skydive") == true, let stop = Self.item(root, "Stop Skydive") {
            _ = AXUIElementPerformAction(stop, "AXPress" as CFString)
            pause(0.2)
        }
        guard !otherDraft() else { return false }
        _ = target.terminate()
        return observe(3) { target.isTerminated }
    }
}

func runSkydive(_ prompt: String, reference: String, seconds: Double) throws -> Receipt {
    watchConnection()
    let session = try Session(prompt, seconds: seconds)
    let outcome = Result {
        let log = try session.send()
        return try session.result(in: log, reference: reference)
    }
    guard session.close() else {
        throw BridgeError("Skydive still open. Check the Mac for an existing draft or session. Return sent by this call: \(session.submitted).")
    }
    return try outcome.get()
}
