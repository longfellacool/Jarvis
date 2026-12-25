import AppKit
import ApplicationServices
import FreefallCore

/// Does a BrowserAction in the browser the person is using, with the
/// browser's own shortcuts. Needs Accessibility; no AI, no screen picture.
/// Every step that acts on a named tab first reads the window's title, so the
/// wrong tab is never closed.
public final class BrowserControl {
    public static let shared = BrowserControl()

    public enum Outcome: Equatable, Sendable {
        case done(String)  // what to say
        case notFound(String)  // no tab with that name
        case failed(String)
    }

    static let bundles: Set<String> = [
        "com.apple.safari", "com.apple.safaritechnologypreview", "com.google.chrome", "com.google.chrome.beta",
        "com.google.chrome.canary", "org.chromium.chromium", "org.mozilla.firefox", "org.mozilla.nightly",
        "org.mozilla.firefoxdeveloperedition", "com.microsoft.edgemac", "com.brave.browser", "com.operasoftware.opera",
        "com.vivaldi.vivaldi", "app.zen-browser.zen",
    ]
    static let firefoxes: Set<String> = ["org.mozilla.firefox", "org.mozilla.nightly", "org.mozilla.firefoxdeveloperedition", "app.zen-browser.zen"]

    private let queue = DispatchQueue(label: "jarvis.browser")
    private var lastUsed: pid_t?
    private var observer: NSObjectProtocol?

    /// Remembers the browser used last, for "close the Walmart tab" said while
    /// another app is in front. Main thread.
    public func watch() {
        guard observer == nil else { return }
        note(NSWorkspace.shared.frontmostApplication)
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] n in self?.note(n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication) }
    }

    private func note(_ app: NSRunningApplication?) {
        if let app, Self.isBrowser(app) { lastUsed = app.processIdentifier }
    }

    public static func isBrowser(_ app: NSRunningApplication?) -> Bool {
        app?.bundleIdentifier.map { bundles.contains($0.lowercased()) } ?? false
    }

    /// The browser to act in, or nil when this is not the browser's to do.
    public func browser(for action: BrowserAction) -> NSRunningApplication? {
        let front = NSWorkspace.shared.frontmostApplication
        if Self.isBrowser(front) { return front }
        // Jarvis's own window in front is not where the person is browsing.
        let own = front?.processIdentifier == getpid()
        if action.needsBrowserInFront, !own { return nil }
        let running = NSWorkspace.shared.runningApplications.filter(Self.isBrowser)
        return running.first { $0.processIdentifier == lastUsed } ?? running.first
    }

    /// `done` runs on the main queue.
    public func run(_ action: BrowserAction, in app: NSRunningApplication, done: @escaping (Outcome) -> Void) {
        KeyboardLayout.shared.warmUp()
        queue.async {
            let r = self.perform(action, in: app)
            DispatchQueue.main.async { done(r) }
        }
    }

    // MARK: - On the queue

    func perform(_ action: BrowserAction, in app: NSRunningApplication) -> Outcome {
        guard AXIsProcessTrusted() else {
            return .failed("I need Accessibility for that. Turn on Jarvis in System Settings, Privacy and Security, Accessibility.")
        }
        guard bringForward(app) else { return .failed("I could not switch to \(app.localizedName ?? "the browser").") }
        let ax = AXNode.application(pid: app.processIdentifier)
        AXUIElementSetMessagingTimeout(ax.element, 1)
        let firefox = Self.firefoxes.contains(app.bundleIdentifier?.lowercased() ?? "")
        let safari = app.bundleIdentifier?.lowercased().hasPrefix("com.apple.safari") ?? false
        let pid = app.processIdentifier

        func key(_ name: String, _ flags: CGEventFlags = []) -> Bool { Self.press(name, flags, pid: pid) }
        func ok(_ sent: Bool, _ say: String) -> Outcome { sent ? .done(say) : .failed("I could not press that shortcut.") }
        // Cmd+Option+Right is "next tab" by position; Safari has only Ctrl+Tab.
        func step(_ forward: Bool) -> Bool {
            if safari { return key("tab", forward ? .maskControl : [.maskControl, .maskShift]) }
            return key(forward ? "right" : "left", [.maskCommand, .maskAlternate])
        }

        /// Cmd+W, and when nothing changes, the browser's own Close Tab menu item.
        func close() -> Bool {
            func now() -> (String, Int, Int) { (Self.title(ax), Self.tabs(ax).count, ax.windows.count) }
            let before = now()
            if key("w", .maskCommand), Self.wait(1.5, { now() != before }) { return true }
            // Two tabs with the same title look alike only when the strip does not answer.
            guard Self.pressMenu(ax, char: "W") else { return false }
            return Self.wait(1.5) { now() != before }
        }
        /// Page Down does nothing while the cursor is in the address bar.
        func inPage() { Self.focusPage(ax) }

        switch action {
        case .closeTab:
            guard Self.window(ax) != nil else { return .failed("There is no browser window open.") }
            return close() ? .done("Closed the tab.") : .failed("The tab did not close. It may be asking you something.")
        case .closeNamed(let name):
            guard find(name, ax: ax, app: app, step: step) else { return .notFound(name) }
            return close() ? .done("Closed the \(name) tab.") : .failed("I found the \(name) tab, but it did not close. It may be asking you something.")
        case .switchTo(let name):
            return find(name, ax: ax, app: app, step: step) ? .done("Here is \(name).") : .notFound(name)
        case .reopenTab: return ok(key("t", [.maskCommand, .maskShift]), "Reopened it.")
        case .nextTab: return ok(step(true), "Next tab.")
        case .previousTab: return ok(step(false), "Previous tab.")
        case .tab(let n): return ok(key(String(n), .maskCommand), "Tab \(n).")
        case .back: return ok(history("[", "left", pid), "Going back.")
        case .forward: return ok(history("]", "right", pid), "Going forward.")
        case .reload: return ok(key("r", .maskCommand), "Reloading.")
        case .newWindow: return ok(key("n", .maskCommand), "New window.")
        case .scrollDown(let pages):
            inPage()
            return ok((0..<pages).allSatisfy { _ in key("pagedown") && Self.settle(0.15) }, "Scrolling down.")
        case .scrollUp(let pages):
            inPage()
            return ok((0..<pages).allSatisfy { _ in key("pageup") && Self.settle(0.15) }, "Scrolling up.")
        case .bottom:
            inPage()
            return ok(firefox || safari ? key("down", .maskCommand) : key("end"), "Bottom of the page.")
        case .top:
            inPage()
            return ok(firefox || safari ? key("up", .maskCommand) : key("home"), "Top of the page.")
        case .zoomIn:
            let plus = KeyboardLayout.shared.stroke(for: "+").map { $0.flags == 0 } ?? false
            return ok(key(plus ? "+" : "=", .maskCommand), "Bigger.")
        case .zoomOut: return ok(key("-", .maskCommand), "Smaller.")
        case .zoomReset: return ok(key("0", .maskCommand), "Normal size.")
        }
    }

    /// Cmd+[ where the keyboard has a plain [ key, else Cmd+Left (Spanish).
    private func history(_ bracket: String, _ arrow: String, _ pid: pid_t) -> Bool {
        let plain = KeyboardLayout.shared.stroke(for: bracket).map { $0.flags == 0 } ?? false
        return Self.press(plain ? bracket : arrow, .maskCommand, pid: pid)
    }

    /// Makes the named tab the front one. True only when the front window's
    /// own title or address says so.
    private func find(_ name: String, ax: AXNode, app: NSRunningApplication, step: (Bool) -> Bool) -> Bool {
        func here() -> Bool {
            guard let w = Self.window(ax) else { return false }
            return BrowserCommand.matches(name, title: w.title, url: Self.address(w))
        }
        if here() { return true }
        // Another window already showing it.
        for w in ax.windows where BrowserCommand.matches(name, title: w.title, url: Self.address(w)) {
            w.set(kAXMainAttribute, kCFBooleanTrue)
            w.perform(kAXRaiseAction)
            if Self.wait(1, here) { return true }
        }
        // The browser's own tab strip.
        for w in ax.windows {
            for t in Self.tabs(in: w) where BrowserCommand.matches(name, title: Self.tabTitle(t), url: nil) {
                w.set(kAXMainAttribute, kCFBooleanTrue)
                w.perform(kAXRaiseAction)
                if t.perform(kAXPressAction), Self.wait(1.5, here) { return true }
            }
        }
        // A strip that does not answer: look through the tabs one by one, back to the start.
        guard Self.tabs(ax).isEmpty, Self.window(ax) != nil else { return false }
        let start = Self.title(ax)
        for _ in 0..<25 {
            guard step(true) else { return false }
            _ = Self.settle(0.25)
            if here() { return true }
            if Self.title(ax) == start { return false }
        }
        return false
    }

    /// Puts the keyboard in the page, unless it is there already.
    static func focusPage(_ ax: AXNode) {
        var n = ax.focused
        for _ in 0..<40 {
            guard let e = n else { break }
            if e.role == "AXWebArea" { return }
            if e.role == "AXWindow" { break }
            n = e.parent
        }
        guard let w = window(ax), let page = webArea(in: w) else { return }
        page.set(kAXFocusedAttribute, kCFBooleanTrue)
        Thread.sleep(forTimeInterval: 0.1)
    }

    /// The biggest page showing in the window.
    static func webArea(in w: AXNode) -> AXNode? {
        var stack: [(AXNode, Int)] = [(w, 0)], best: (AXNode, CGFloat)?, seen = 0
        let end = ProcessInfo.processInfo.systemUptime + 0.8
        while let (n, depth) = stack.popLast(), seen < 700, ProcessInfo.processInfo.systemUptime < end {
            seen += 1
            if n.role == "AXWebArea" {
                let area = n.frame.map { $0.width * $0.height } ?? 0
                if best == nil || area > best!.1 { best = (n, area) }
                continue
            }
            if depth < 14 { stack += n.children.map { ($0, depth + 1) } }
        }
        return best?.0
    }

    /// The menu item with this Cmd shortcut and no other modifier.
    static func pressMenu(_ ax: AXNode, char: String) -> Bool {
        guard let bar = ax.node(kAXMenuBarAttribute) else { return false }
        for menu in bar.children {
            for list in menu.children {
                for item in list.children where item.string(kAXMenuItemCmdCharAttribute)?.uppercased() == char
                    && (item.attr(kAXMenuItemCmdModifiersAttribute) as? Int ?? 0) == 0 && item.enabled {
                    return item.perform(kAXPressAction)
                }
            }
        }
        return false
    }

    static func window(_ ax: AXNode) -> AXNode? {
        ax.node(kAXFocusedWindowAttribute) ?? ax.node(kAXMainWindowAttribute) ?? ax.windows.first
    }

    static func title(_ ax: AXNode) -> String { window(ax)?.title ?? "" }

    static func address(_ w: AXNode) -> String? { w.string(kAXDocumentAttribute) }

    static func tabTitle(_ t: AXNode) -> String {
        [t.title, t.label, t.value ?? ""].first { !$0.isEmpty && $0 != "0" && $0 != "1" } ?? ""
    }

    static func tabs(_ ax: AXNode) -> [AXNode] { window(ax).map(tabs(in:)) ?? [] }

    /// The tabs of a window's strip. Never looks inside the page itself.
    static func tabs(in w: AXNode) -> [AXNode] {
        var stack: [(AXNode, Int, Bool)] = [(w, 0, false)], out: [AXNode] = [], seen = 0
        let end = ProcessInfo.processInfo.systemUptime + 0.8
        while let (n, depth, strip) = stack.popLast(), seen < 700, ProcessInfo.processInfo.systemUptime < end {
            seen += 1
            let role = n.role
            if role == "AXWebArea" { continue }
            if role == "AXRadioButton" || n.subrole == "AXTabButton", strip {
                out.append(n)
                continue
            }
            guard depth < 12 else { continue }
            let inStrip = strip || role == "AXTabGroup"
            stack += n.children.reversed().map { ($0, depth + 1, inStrip) }
        }
        return out
    }

    /// Opening an app that is running brings it forward even from the background.
    private func bringForward(_ app: NSRunningApplication) -> Bool {
        let ax = AXNode.application(pid: app.processIdentifier)
        AXUIElementSetMessagingTimeout(ax.element, 1)
        func front() -> Bool { ax.attr(kAXFrontmostAttribute) as? Bool ?? false }
        if front() { return true }
        if ax.set(kAXFrontmostAttribute, kCFBooleanTrue), Self.wait(1, front) { return Self.settle(0.2) }
        guard let url = app.bundleURL else { return false }
        DispatchQueue.main.async {
            let cfg = NSWorkspace.OpenConfiguration()
            cfg.activates = true
            NSWorkspace.shared.openApplication(at: url, configuration: cfg)
        }
        return Self.wait(3, front) && Self.settle(0.2)
    }

    static func settle(_ s: TimeInterval) -> Bool { Thread.sleep(forTimeInterval: s); return true }

    static func wait(_ limit: TimeInterval, _ until: () -> Bool) -> Bool {
        let end = ProcessInfo.processInfo.systemUptime + limit
        repeat {
            if until() { return true }
            Thread.sleep(forTimeInterval: 0.05)
        } while ProcessInfo.processInfo.systemUptime < end
        return false
    }

    static let codes: [String: CGKeyCode] = ["tab": 48, "left": 123, "right": 124, "down": 125, "up": 126,
                                             "pageup": 116, "pagedown": 121, "home": 115, "end": 119]

    /// One shortcut, sent to that browser only.
    static func press(_ name: String, _ flags: CGEventFlags, pid: pid_t) -> Bool {
        var f = flags
        let code: CGKeyCode
        if let c = codes[name] {
            code = c
            if name != "tab" { f.insert(.maskSecondaryFn) }
            if ["left", "right", "up", "down"].contains(name) { f.insert(.maskNumericPad) }
        } else if let s = KeyboardLayout.shared.stroke(for: name) {
            code = CGKeyCode(s.code)
            f.formUnion(CGEventFlags(rawValue: s.flags))
        } else {
            return false
        }
        let src = CGEventSource(stateID: .privateState)
        for down in [true, false] {
            guard let e = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: down) else { return false }
            e.flags = f
            e.postToPid(pid)
            Thread.sleep(forTimeInterval: 0.03)
        }
        return true
    }
}
