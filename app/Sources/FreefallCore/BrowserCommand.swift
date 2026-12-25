import Foundation

/// Everyday browsing said out loud: "close the Walmart tab", "scroll down",
/// "go back". The app does these itself (BrowserControl), with no AI and no
/// credits. Pure: only the words are read here.
public enum BrowserAction: Equatable, Sendable {
    case closeTab, closeNamed(String), reopenTab
    case nextTab, previousTab, tab(Int), switchTo(String)
    case back, forward, reload, newWindow
    case scrollDown(pages: Int), scrollUp(pages: Int), top, bottom
    case zoomIn, zoomOut, zoomReset

    /// "Go back" and "scroll down" mean the app in front, so they are the
    /// browser's only when a browser is in front. A tab is always a browser's.
    public var needsBrowserInFront: Bool {
        switch self {
        case .closeTab, .closeNamed, .reopenTab, .nextTab, .previousTab, .tab, .switchTo: return false
        default: return true
        }
    }
}

public enum BrowserCommand {
    static let numbers = ["one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8,
                          "first": 1, "second": 2, "third": 3, "fourth": 4, "fifth": 5, "sixth": 6, "seventh": 7, "eighth": 8]
    /// "Close all tabs", "close the other tab": more than one tab, or not a name.
    static let notNames = #"\b(all|every|other|others|both|new|next|previous|last|first|second|third|and|then|except|empty|blank|duplicate|old)\b"#

    static func has(_ s: String, _ pattern: String) -> Bool { s.range(of: pattern, options: .regularExpression) != nil }

    /// A page or site as a person names it: "the walmart.com" -> "walmart".
    static func name(_ said: String) -> String? {
        var n = EverydayOpen.cut(said, #"^(the|my|that|this|la|el)\s+"#)
        n = EverydayOpen.cut(n, #"^www\."#)
        n = EverydayOpen.cut(n, #"(\.|\s+dot\s+)(com|org|net|gov|edu|tv)$"#).trimmingCharacters(in: .whitespaces)
        guard n.count >= 2, n.split(separator: " ").count <= 5, !has(n, notNames) else { return nil }
        return n
    }

    public static func parse(_ text: String) -> BrowserAction? {
        guard var s = EverydayOpen.normal(text) else { return nil }
        s = EverydayOpen.cut(s, #"\s+(in|on)\s+(firefox|safari|(google\s+)?chrome|(the|my)\s+browser)$"#)
        let det = #"(?:\s+(?:the|this|that|my|current|open|la|esta))*"#
        let tab = #"\s+(?:tab|pestana)"#

        if has(s, "^(close|shut|cierra|exit)(\\s+out)?\(det)\(tab)$") { return .closeTab }
        if has(s, #"^(reopen|re-open|restore|bring\s+back|undo\s+close)(\s+(the|my|that|last|closed))*\s+tab$"#) { return .reopenTab }
        for p in [#"^(?:close|shut|cierra)(?:\s+out)?\s+(?:the\s+|my\s+)?tab\s+(?:with|for|of|called|named)\s+(.+)$"#,
                  #"^cierra\s+la\s+pestana\s+de\s+(.+)$"#,
                  #"^(?:close|shut|cierra)(?:\s+out)?\s+(.+?)\s+(?:tab|page|web\s*page|website|web\s+site|site)$"#] {
            if let g = EverydayOpen.groups(s, p) {
                if has(g[0], #"^(the|this|that|web|current)$"#) { return .closeTab }
                return name(g[0]).map { .closeNamed($0) }
            }
        }
        // "Close Walmart": a site Jarvis knows; any other name can be an app.
        if let g = EverydayOpen.groups(s, #"^(?:close|cierra)\s+(.+)$"#), let n = name(g[0]),
           EverydayOpen.sites[n] != nil || has(g[0], #"\.(com|org|net|gov|edu|tv)$"#) { return .closeNamed(n) }

        if has(s, #"^((go|switch|move)\s+to\s+)?(the\s+)?next\s+tab$"#) { return .nextTab }
        if has(s, #"^((go|switch|move)\s+(back\s+)?to\s+)?(the\s+)?previous\s+tab$"#) { return .previousTab }
        if let g = EverydayOpen.groups(s, #"^(?:(?:go|switch|move)\s+to|open|show(?:\s+me)?)\s+(?:the\s+)?(?:tab\s+(?:number\s+)?([a-z]+|[1-8])|([a-z]+)\s+tab)$"#) {
            let w = g[0].isEmpty ? g[1] : g[0]
            if let n = numbers[w] ?? Int(w) { return .tab(n) }
        }
        if let g = EverydayOpen.groups(s, #"^(?:go|switch|move|change)\s+(?:back\s+)?to\s+(.+?)\s+tab$"#), let n = name(g[0]) { return .switchTo(n) }

        if has(s, #"^((go|navigate|page)\s+)?back(\s+(a|one)\s+page)?$|^(go\s+(back\s+)?to\s+(the\s+)?)?previous\s+page$|^(regresa|atras|ve\s+atras)$"#) { return .back }
        if has(s, #"^(go|navigate|page)\s+forward(\s+(a|one)\s+page)?$"#) { return .forward }
        if has(s, #"^(reload|refresh|recarga)(\s+(the|this|la))?(\s+(page|tab|site|website|pagina))?$"#) { return .reload }
        if has(s, #"^open(\s+up)?\s+(a\s+|another\s+)?new\s+window$"#) { return .newWindow }

        if has(s, #"^(scroll|go|jump|move)\s+(back\s+)?(all\s+the\s+way\s+)?((down|up)\s+)?to\s+(the\s+)?(very\s+)?(bottom|end)(\s+of\s+(the|this)\s+page)?$|^scroll\s+all\s+the\s+way\s+down$"#) { return .bottom }
        if has(s, #"^(scroll|go|jump|move)\s+(back\s+)?(all\s+the\s+way\s+)?((down|up)\s+)?to\s+(the\s+)?(very\s+)?top(\s+of\s+(the|this)\s+page)?$|^scroll\s+all\s+the\s+way\s+(back\s+)?up$"#) { return .top }
        let far = has(s, #"\ba\s+lot\b"#) ? 3 : 1
        let more = #"(\s+(a\s+(little|bit|little\s+bit|lot|page)|more|again|some|some\s+more|the\s+page|this\s+page|la\s+pagina))*$"#
        if has(s, #"^((scroll|page)\s+(back\s+)?down|baja)"# + more) { return .scrollDown(pages: far) }
        if has(s, #"^((scroll|page)\s+(back\s+)?up|sube)"# + more) { return .scrollUp(pages: far) }

        if has(s, #"^zoom\s+in(\s+(more|a\s+(little|bit)))?$|^make\s+(it|this|the\s+(page|text|words|letters))\s+(bigger|larger)$"#) { return .zoomIn }
        if has(s, #"^zoom\s+out(\s+(more|a\s+(little|bit)))?$|^make\s+(it|this|the\s+(page|text|words|letters))\s+smaller$"#) { return .zoomOut }
        if has(s, #"^(reset(\s+the)?\s+zoom|normal\s+zoom|zoom\s+(back\s+)?to\s+normal)$"#) { return .zoomReset }
        return nil
    }

    /// Whether a tab with this title and address is the one the person named.
    public static func matches(_ name: String, title: String, url: String?) -> Bool {
        func plain(_ s: String) -> String {
            s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US"))
        }
        let want = plain(name).split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        guard !want.isEmpty else { return false }
        // The browser's own name is not part of the page: "Mail - Google Chrome".
        let page = plain(title).replacingOccurrences(
            of: #"\s+[-—–]\s+(google chrome|chromium|mozilla firefox|firefox|microsoft edge|brave|opera|vivaldi)\b.*$"#,
            with: "", options: .regularExpression)
        let host = url.flatMap { URL(string: $0)?.host }.map(plain) ?? ""
        let inTitle = Set(page.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init))
        if want.allSatisfy({ w in inTitle.contains(w) || (w.count >= 4 && inTitle.contains { $0.hasPrefix(w) }) }) { return true }
        return host.split(separator: ".").contains { String($0) == want.joined() }
    }
}
