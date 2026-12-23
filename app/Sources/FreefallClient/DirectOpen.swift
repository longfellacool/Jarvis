import AppKit
import FreefallCore

/// Opens an app, a folder or an https page and brings it forward, with
/// NSWorkspace only: needs no macOS permission.
public enum DirectOpen {
    /// nil when this Mac has no such app or folder: the request is then the brain's.
    public static func resolve(_ name: String) -> OpenTarget? {
        if name.hasPrefix("https://") {
            return ((try? OpenTarget.linkURL(name)) ?? nil).map { .link(url: $0, browser: nil) }
        }
        let fm = FileManager.default
        let isFolder: (String) -> Bool = { p in
            var dir: ObjCBool = false
            return fm.fileExists(atPath: p, isDirectory: &dir) && dir.boolValue && !NSWorkspace.shared.isFilePackage(atPath: p)
        }
        if let t = OpenTarget.resolve(name, home: fm.homeDirectoryForCurrentUser.path, isFolder: isFolder,
                                      list: { (try? fm.contentsOfDirectory(atPath: $0)) ?? [] }) { return t }
        if let url = Apps.find(name)?.bundleURL { return .app(path: url.path) }
        return ApplicationNames.installed(name)
    }

    /// What to call it out loud.
    public static func label(_ t: OpenTarget) -> String {
        switch t {
        case .app(let path): return ((path as NSString).lastPathComponent as NSString).deletingPathExtension
        case .folder(let path): return (path as NSString).lastPathComponent
        case .link(let url, _): return (url.host ?? "the page").replacingOccurrences(of: "www.", with: "")
        }
    }

    /// `done` runs on the main queue: nil when it opened, else macOS's reason.
    public static func open(_ t: OpenTarget, done: @escaping (String?) -> Void) {
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.activates = true
        let finish: (NSRunningApplication?, Error?) -> Void = { _, e in
            DispatchQueue.main.async { done(e?.localizedDescription) }
        }
        let ws = NSWorkspace.shared
        switch t {
        case .app(let path): ws.openApplication(at: URL(fileURLWithPath: path), configuration: cfg, completionHandler: finish)
        case .link(let url, _): ws.open(url, configuration: cfg, completionHandler: finish)
        case .folder(let path):
            guard let finder = ws.urlForApplication(withBundleIdentifier: "com.apple.finder") else { return done("Finder is missing") }
            ws.open([URL(fileURLWithPath: path, isDirectory: true)], withApplicationAt: finder, configuration: cfg, completionHandler: finish)
        }
    }
}

/// What Jarvis heard and did, for finding problems: ~/Library/Logs/Freefall/jarvis.log.
/// Text only, on this Mac only, the last ~300 lines, readable by this user only.
public enum JarvisLog {
    static let queue = DispatchQueue(label: "jarvis.log")
    public static func add(_ line: String) {
        let stamp = ISO8601DateFormatter().string(from: Date())
        let clean = line.replacingOccurrences(of: "\n", with: " ").prefix(300)
        queue.async {
            let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Freefall")
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let url = dir.appendingPathComponent("jarvis.log")
            var lines = ((try? String(contentsOf: url, encoding: .utf8)) ?? "").split(separator: "\n").suffix(300).map(String.init)
            lines.append("\(stamp) \(clean)")
            try? (lines.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        }
    }
}
