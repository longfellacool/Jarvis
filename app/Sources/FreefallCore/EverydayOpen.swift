import Foundation

/// "Open Calculator", "go to walmart.com", "open a new tab": requests that only
/// open something. The app does these itself, with no AI, no screen and no
/// Accessibility, so they work even when nothing else is set up. The same
/// phrases as src/freefall/everyday.py; anything with a second step is nil and
/// goes to the brain. Pure: whether an app exists is the caller's to find out.
public enum EverydayOpen {
    static let sites: [String: String] = [
        "amazon": "www.amazon.com", "best buy": "www.bestbuy.com", "bestbuy": "www.bestbuy.com", "costco": "www.costco.com",
        "craigslist": "www.craigslist.org", "ebay": "www.ebay.com", "espn": "www.espn.com", "etsy": "www.etsy.com",
        "facebook": "www.facebook.com", "github": "github.com", "gmail": "mail.google.com", "google": "www.google.com",
        "google drive": "drive.google.com", "google maps": "maps.google.com", "home depot": "www.homedepot.com",
        "hulu": "www.hulu.com", "instagram": "www.instagram.com", "linkedin": "www.linkedin.com",
        "netflix": "www.netflix.com", "pinterest": "www.pinterest.com", "reddit": "www.reddit.com",
        "target": "www.target.com", "tiktok": "www.tiktok.com", "twitch": "www.twitch.tv", "twitter": "x.com",
        "walmart": "www.walmart.com", "wikipedia": "www.wikipedia.org", "yahoo": "www.yahoo.com",
        "youtube": "www.youtube.com",
    ]
    /// Where each site's own search lives; the words go on the end.
    static let searches: [String: String] = [
        "amazon": "https://www.amazon.com/s?k=", "best buy": "https://www.bestbuy.com/site/searchpage.jsp?st=",
        "ebay": "https://www.ebay.com/sch/i.html?_nkw=", "etsy": "https://www.etsy.com/search?q=",
        "google": "https://www.google.com/search?q=", "google maps": "https://www.google.com/maps/search/?api=1&query=",
        "reddit": "https://www.reddit.com/search/?q=", "target": "https://www.target.com/s?searchTerm=",
        "walmart": "https://www.walmart.com/search?q=", "wikipedia": "https://en.wikipedia.org/w/index.php?search=",
        "youtube": "https://www.youtube.com/results?search_query=",
    ]
    /// A search for something on this Mac or on the page is the brain's.
    static let notWeb = #"\b(my|files?|folders?|e?mails?|messages?|photos?|downloads|desktop|documents|this page|contacts?)\b"#
    /// "... and open the first one": a second step, also the brain's.
    static let secondStep = #"\b(and|then|y)\s+(then\s+)?(open|click|buy|add|tell|read|order|show|find|pick|put|send|get|play|sort|go|compra|abre)\b"#

    /// The name in `searches` for "walmart", "walmart.com" or "the walmart website".
    public static func searchable(_ said: String) -> String? {
        var n = cut(said.lowercased(), #"^the\s+"#)
        n = cut(n, #"\s+(website|web\s+site|site|page|tab|app)$"#)
        n = cut(n, #"^www\."#)
        n = cut(n, #"(\.|\s+dot\s+)(com|org)$"#)
        if n == "bestbuy" { n = "best buy" }
        return searches[n] == nil ? nil : n
    }

    static func searchURL(_ words: String, on site: String) -> String? {
        let w = words.trimmingCharacters(in: CharacterSet(charactersIn: " ,.?!"))
        guard !w.isEmpty, let base = searches[site],
              let q = w.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789-_. "))
        else { return nil }
        return base + q.replacingOccurrences(of: " ", with: "+")
    }

    /// The groups of the first match, "" for one that is absent.
    static func groups(_ s: String, _ pattern: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
        return (1..<m.numberOfRanges).map { i in Range(m.range(at: i), in: s).map { String(s[$0]) } ?? "" }
    }

    /// "search for dog food on Walmart", "search Walmart for dog food", "look
    /// up monster trucks". With no site named: the one just opened, else Google.
    static func search(_ s: String, lastSite: String?) -> String? {
        guard s.range(of: secondStep, options: .regularExpression) == nil else { return nil }
        if let g = groups(s, #"^(?:search|busca\s+en|look\s+(?:in|on))\s+(.+?)\s+for\s+(.+)$"#), let site = searchable(g[0]) {
            return searchURL(g[1], on: site)
        }
        guard let g = groups(s, #"^(?:check\s+)?(search(?:\s+up)?(?:\s+for)?|look\s+up|google|busca|buscar|find|look\s+for|shop\s+for)\s+(.+)$"#)
        else { return nil }
        let verb = g[0]
        var words = g[1]
        var site: String?
        // The last "on/in ..." that names a site: "books on tape on Amazon".
        if let p = groups(words, #"^(.+)\s+(?:inside\s+of|inside|within|on|in|at|from|en)\s+(.+?)$"#), let named = searchable(p[1]) {
            words = p[0]
            site = named
        }
        if verb == "google" { site = site ?? "google" }
        if site == nil {
            // "find" and "look for" without a site can mean this Mac.
            guard !["find", "look for", "shop for"].contains(verb),
                  words.range(of: notWeb, options: .regularExpression) == nil else { return nil }
            site = lastSite.flatMap(searchable) ?? "google"
        }
        return searchURL(words, on: site!)
    }

    static let apps: [String: String] = [
        "chrome": "Google Chrome", "word": "Microsoft Word", "excel": "Microsoft Excel", "powerpoint": "Microsoft PowerPoint",
        "settings": "System Settings", "system preferences": "System Settings",
        "calculadora": "Calculator", "calendario": "Calendar", "notas": "Notes", "correo": "Mail", "mensajes": "Messages",
        "fotos": "Photos", "musica": "Music", "mapas": "Maps", "ajustes": "System Settings", "clima": "Weather",
        "recordatorios": "Reminders", "descargas": "Downloads", "documentos": "Documents", "escritorio": "Desktop",
    ]
    static let endings: Set<String> = ["com", "org", "net", "gov", "edu", "tv", "io", "co", "us", "mx", "ai", "app", "dev"]
    /// Words that make a request more than one step, or not a name.
    static let more: Set<String> = ["and", "then", "in", "into", "on", "with", "for", "from", "y", "luego", "en", "con",
                                    "it", "this", "that", "tab", "window", "file", "door"]

    static func cut(_ s: String, _ pattern: String) -> String {
        s.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
    }

    /// The request in plain lowercase, without "can you", "please" and the
    /// like; nil: not a short spoken request.
    static func normal(_ text: String) -> String? {
        guard text.count <= 160, !text.contains(where: { "\n\"“”‘«»".contains($0) }) else { return nil }
        var s = text.replacingOccurrences(of: "’", with: "'")
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US"))
            .trimmingCharacters(in: CharacterSet(charactersIn: " .!?¡¿,"))
        s = cut(s, #"^((please|hey|ok|okay|jarvis|just|go ahead and|(can|could|would|will) you|i (want|need) you to|por favor|oye|puedes|podrias|quiero que)[,\s]+)+"#)
        s = cut(s, #"([,\s]+(please|for me|right now|now|por favor))+$"#)
        return s
    }

    /// "Close Safari", "quit the Calculator app": the app's name.
    public static func closeTarget(_ text: String) -> String? {
        guard let s = normal(text), let g = groups(s, #"^(?:close|quit|exit|shut|cierra)(?:\s+(?:out|down))?\s+(?:the\s+|my\s+|la\s+|el\s+)?(.+?)(?:\s+(?:app|application|program|browser))?$"#) else { return nil }
        let name = g[0]
        if let app = apps[name] { return app }
        let words = name.split(separator: " ").map(String.init)
        guard (1...4).contains(words.count), !words.contains(where: more.contains),
              !words.contains(where: ["all", "every", "everything", "computer", "mac", "window", "windows", "tabs"].contains) else { return nil }
        return name
    }

    /// Only the start of a request ("Close"): asked about, never sent to the AI.
    public static func unfinished(_ text: String) -> String? {
        guard let s = normal(text) else { return nil }
        return ["close": "Close", "open": "Open", "search": "Search for", "search for": "Search for", "go to": "Go to",
                "switch to": "Switch to", "look up": "Look up"][s]
    }

    /// An https address, or the name of an app or folder; nil: not this kind of request.
    /// `lastSite`: the site opened a moment ago, where a plain "search for ..." goes.
    public static func target(_ text: String, lastSite: String? = nil) -> String? {
        guard var s = normal(text) else { return nil }
        // "Inside of Walmart, can you search for dog food": the site said first.
        if let g = groups(s, #"^(?:inside\s+of|inside|in|on)\s+(.+?)[,\s]+(?:(?:can|could)\s+you\s+)?((?:search|look\s+up|look\s+for|find|shop\s+for)\s+.+)$"#),
           let site = searchable(g[0]) {
            s = g[1] + " on " + site
        }
        let newTab = #"^(open|abre)\s+(up\s+)?((a|another|una)\s+)?(new\s+tab|nueva\s+pestana)"#
        if s.range(of: newTab + "$", options: .regularExpression) != nil { return "https://www.google.com" }
        s = cut(s, newTab + #"\s+(and\s+then|and|then|y)\s+"#)
        if s.range(of: #"^(check|show\s+me|open|see|look\s+up|pull\s+up|revisa|checa)\s+(the\s+|el\s+)?(weather|clima)(\s+(app|forecast|today|outside|hoy))*$"#,
                   options: .regularExpression) != nil { return "Weather" }

        let weather = #"^(?:(?:check|show\s+me|tell\s+me|get|see|look\s+up|pull\s+up|what's|whats|what\s+is|how's|how\s+is|revisa|checa)\s+)(?:the\s+|el\s+)?(?:weather|clima)(?:\s+(?:like|forecast|today|outside|right\s+now|now|for\s+me|hoy))*(?:\s+(?:in|for|en)\s+([a-z .'-]{2,40}?))?(?:\s+(?:today|right\s+now|now))?$"#
        if let g = groups(s, weather) {
            return g[0].isEmpty ? "Weather" : searchURL("weather " + g[0], on: "google")
        }
        if let url = search(s, lastSite: lastSite) { return url }

        let go = #"^(go\s+(on\s+)?to|take\s+me\s+to|navigate\s+to|visit|ve\s+a|entra\s+a)\s+"#
        let open = #"^(open(\s+up)?|launch|start|pull\s+up|bring\s+up|abre|abrir)\s+"#
        let opens = s.range(of: open, options: .regularExpression) != nil
        guard opens || s.range(of: go, options: .regularExpression) != nil else { return nil }
        var name = cut(s, opens ? open : go)
        name = cut(name, #"^(the|my|el|la|los|las|mi|mis)\s+"#)
        name = cut(name, #"\s+(tab|website|web\s+site|site|web\s+page|page|homepage|app|application|folder)$"#)
        name = name.trimmingCharacters(in: .whitespaces)
        if let site = sites[name] { return "https://" + site }
        let host = name.replacingOccurrences(of: #"\s+dot\s+"#, with: ".", options: .regularExpression)
        if host.range(of: #"^([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,10}$"#, options: .regularExpression) != nil,
           let end = host.split(separator: ".").last, endings.contains(String(end)) {
            return "https://" + host
        }
        guard opens else { return nil }
        if let app = apps[name] { return app }
        let words = name.split(separator: " ").map(String.init)
        guard (1...4).contains(words.count), !words.contains(where: more.contains),
              name.range(of: #"^[a-z0-9 .'&+-]+$"#, options: .regularExpression) != nil else { return nil }
        return name
    }
}
