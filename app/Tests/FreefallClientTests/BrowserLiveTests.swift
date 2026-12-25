import AppKit
import FreefallCore
import Testing
@testable import FreefallClient

/// Drives real browsers with real pages. Only on the test machine
/// (JARVIS_LIVE_BROWSER=1): it opens and closes windows.
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["JARVIS_LIVE_BROWSER"] == "1"))
struct BrowserLiveTests {
    /// A long page whose title says where it is scrolled and how big it is.
    static func page(_ dir: URL, _ name: String) throws -> URL {
        let html = """
        <!doctype html><meta charset=utf-8><title>\(name)</title><body style="height:9000px;margin:0"><h1>\(name)</h1>
        <script>const r0=devicePixelRatio;let n=+(sessionStorage.n||0)+1;sessionStorage.n=n;
        function t(){const y=scrollY,m=document.documentElement.scrollHeight-innerHeight;
        document.title="\(name)"+(y<5?" attop":y>m-5?" atbottom":" middle")+(devicePixelRatio>r0?" big":"")+" load"+n}
        addEventListener("scroll",t);addEventListener("resize",t);t()</script>
        """
        let url = dir.appendingPathComponent("\(name).html")
        try html.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    /// Straight to the log, so a stuck run still shows how far it got.
    func log(_ line: String) {
        let path = "/tmp/jarvis-live.log"
        if !FileManager.default.fileExists(atPath: path) { FileManager.default.createFile(atPath: path, contents: nil) }
        guard let f = FileHandle(forWritingAtPath: path) else { return }
        f.seekToEndOfFile()
        f.write(Data((line + "\n").utf8))
        try? f.close()
    }

    /// Through /usr/bin/open, which does not wait for the browser's first-run work.
    static func open(_ url: URL?, _ bundle: String, first: Bool = false) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        p.arguments = ["-b", bundle] + (url.map { [$0.path] } ?? [])
        if first, bundle == "com.google.Chrome" {
            p.arguments! += ["--args", "--no-first-run", "--no-default-browser-check", "--use-mock-keychain",
                             "--user-data-dir=/tmp/jarvis-chrome-\(UUID().uuidString)"]
        }
        try p.run()
    }

    /// One browser, or all of them.
    static var bundles: [String] {
        ProcessInfo.processInfo.environment["JARVIS_LIVE_BUNDLE"].map { [$0] } ?? ["com.google.Chrome", "org.mozilla.firefox", "com.apple.Safari"]
    }

    @Test(arguments: bundles)
    func everydayBrowsing(_ bundle: String) async throws {
        try #require(AXIsProcessTrusted(), "the test machine must allow Accessibility")
        log("LIVE \(bundle) start")
        let dir = URL(fileURLWithPath: "/tmp/jarvis-live-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Self.open(try Self.page(dir, "Walmart"), bundle, first: true)
        var found: NSRunningApplication?
        for _ in 0..<60 {
            found = NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first
            if let found, !AXNode.application(pid: found.processIdentifier).windows.isEmpty { break }
            try await Task.sleep(for: .seconds(1))
        }
        let app = try #require(found, "\(bundle) did not start")
        try await Task.sleep(for: .seconds(5))
        for name in ["Reddit", "Target"] {
            try Self.open(try Self.page(dir, name), bundle)
            try await Task.sleep(for: .seconds(4))
        }
        let ax = AXNode.application(pid: app.processIdentifier)
        log("LIVE \(bundle) pages open, pid \(app.processIdentifier)")
        await MainActor.run { KeyboardLayout.shared.warmUp() }
        log("LIVE \(bundle) keyboard ready")
        let control = BrowserControl()

        /// Says it as the user would, then checks the page's own title.
        func say(_ words: String, _ check: @escaping (String) -> Bool) {
            Thread.sleep(forTimeInterval: 1)  // nobody talks faster; smooth scrolling is over
            let action = BrowserCommand.parse(words)
            let out = action.map { control.perform($0, in: app) }
            let ok = BrowserControl.wait(4) { check(BrowserControl.title(ax)) }
            let line = "LIVE \(app.localizedName ?? bundle) | \(words) | \(ok ? "PASS" : "FAIL") | \(out.map { "\($0)" } ?? "not understood") | title: \(BrowserControl.title(ax))"
            log(line)
            #expect(ok, "\(line)")
        }
        log("LIVE \(app.localizedName ?? bundle) windows: \(ax.windows.map(\.title)) tabs: \(BrowserControl.tabs(ax).map(BrowserControl.tabTitle))")
        if let w = BrowserControl.window(ax) {
            var stack = [(w, 0)], lines = 0
            while let (n, d) = stack.popLast(), lines < 45 {
                lines += 1
                log("LIVE tree " + String(repeating: " ", count: d) + n.role + "/" + n.subrole + " " + n.title.prefix(40))
                if d < 7, n.role != "AXWebArea" { stack += n.children.reversed().map { ($0, d + 1) } }
            }
            let f = ax.focused
            log("LIVE focused \(f?.role ?? "none") \(f?.title ?? "")")
        }
        let shot = Process()
        shot.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        shot.arguments = ["-x", "-t", "jpg", "/tmp/mid.jpg"]
        try shot.run()
        shot.waitUntilExit()
        say("switch to the Walmart tab") { $0.contains("Walmart") }
        say("scroll down") { $0.contains("Walmart middle") }
        say("scroll to the bottom") { $0.contains("atbottom") }
        say("scroll up") { $0.contains("middle") }
        say("scroll to the top") { $0.contains("attop") }
        say("zoom in") { $0.contains("big") }
        say("zoom back to normal") { !$0.contains("big") }
        say("refresh the page") { $0.contains("load2") }
        say("next tab") { !$0.contains("Walmart") }
        say("previous tab") { $0.contains("Walmart") }
        say("switch to the Reddit tab") { $0.contains("Reddit") }
        say("close the Walmart tab") { !$0.contains("Walmart") && !$0.isEmpty }
        // It is really gone, and the others are not.
        let gone = control.perform(.switchTo("walmart"), in: app)
        log("LIVE \(app.localizedName ?? bundle) | Walmart is gone | \(gone == .notFound("walmart") ? "PASS" : "FAIL") | \(gone)")
        #expect(gone == .notFound("walmart"))
        say("switch to the Target tab") { $0.contains("Target") }
        say("switch to the Reddit tab") { $0.contains("Reddit") }
        say("close this tab") { !$0.contains("Reddit") }
        say("reopen the last closed tab") { $0.contains("Reddit") }
        app.terminate()
    }
}
