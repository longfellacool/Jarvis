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

    /// An https address, or the name of an app or folder; nil: not this kind of request.
    public static func target(_ text: String) -> String? {
        guard text.count <= 160, !text.contains(where: { "\n\"“”‘«»".contains($0) }) else { return nil }
        var s = text.replacingOccurrences(of: "’", with: "'")
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US"))
            .trimmingCharacters(in: CharacterSet(charactersIn: " .!?¡¿,"))
        s = cut(s, #"^((please|hey|ok|okay|jarvis|just|go ahead and|(can|could|would|will) you|i (want|need) you to|por favor|oye|puedes|podrias|quiero que)[,\s]+)+"#)
        s = cut(s, #"([,\s]+(please|for me|right now|now|por favor))+$"#)
        let newTab = #"^(open|abre)\s+(up\s+)?((a|another|una)\s+)?(new\s+tab|nueva\s+pestana)"#
        if s.range(of: newTab + "$", options: .regularExpression) != nil { return "https://www.google.com" }
        s = cut(s, newTab + #"\s+(and\s+then|and|then|y)\s+"#)
        if s.range(of: #"^(check|show\s+me|open|see|look\s+up|pull\s+up|revisa|checa)\s+(the\s+|el\s+)?(weather|clima)(\s+(app|forecast|today|outside|hoy))*$"#,
                   options: .regularExpression) != nil { return "Weather" }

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
