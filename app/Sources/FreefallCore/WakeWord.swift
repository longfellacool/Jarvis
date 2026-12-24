import Foundation

/// "Hey Jarvis": finds the wake phrase in a running transcript and decides
/// when the request after it is complete. Pure and clock-injected: no
/// microphone and no recognizer here, so tests drive it with plain text.
public enum WakePhrase {
    /// How recognizers write the name, in English and in Spanish.
    static let names: Set<String> = ["jarvis", "jarvus", "jervis", "jarves", "jarvi", "yarvis", "harvis", "charvis"]
    /// The word before it. The name alone never wakes the app, so talking
    /// about Jarvis does not start it.
    static let openers: Set<String> = ["hey", "hay", "hei", "ey", "ei", "he", "hi", "hello", "ok", "okay", "oye", "oy", "hola"]
    static let cancels: Set<String> = ["stop", "cancel", "nevermind", "never mind", "stop it", "stop that",
                                       "para", "cancela", "detente", "olvidalo", "alto"]

    /// Just "Hey" (when that is on): only as the first word after a pause.
    static let heys: Set<String> = ["hey", "ey", "hei", "heyy"]
    /// How the name also comes out right after "Hey".
    static let nearNames: Set<String> = ["travis", "garvis", "jarvice", "jarviss"]
    /// "Hey ..." said to somebody else: dropped, never sent.
    static let otherPeople: Set<String> = ["siri", "alexa", "cortana", "guys", "everyone", "everybody", "there", "man", "dude",
                                           "bro", "buddy", "babe", "baby", "honey", "mom", "dad", "mama", "papa", "friend", "friends"]
    static let greetings = ["how are you", "hows it going", "how is it going", "whats up", "what up", "whats going on",
                            "how have you been", "que tal", "como estas", "que onda"]

    static func words(_ s: String) -> [Substring] { s.split(whereSeparator: \.isWhitespace) }

    /// The words after "Hey", without the name when it was said too.
    static func afterHey(_ words: ArraySlice<Substring>) -> String {
        var w = words
        if let f = w.first.map(fold), names.contains(f) || nearNames.contains(f) { w = w.dropFirst() }
        return w.joined(separator: " ")
    }

    /// Talk to a person that began with "Hey", not a request.
    public static func isSmallTalk(_ request: String) -> Bool {
        let w = words(request).map(fold).filter { !$0.isEmpty }
        guard let first = w.first else { return false }
        let t = w.joined(separator: " ")
        return otherPeople.contains(first) || greetings.contains { t == $0 || t.hasPrefix($0 + " ") }
    }

    static func fold(_ s: Substring) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US"))
            .filter { $0.isLetter || $0.isNumber }
    }

    /// The text after the last wake phrase ("" when nothing follows it yet);
    /// nil when the phrase was not said.
    public static func request(in transcript: String) -> String? {
        let words = transcript.split(whereSeparator: \.isWhitespace)
        guard words.count >= 2 else { return nil }
        for i in stride(from: words.count - 1, through: 1, by: -1)
        where names.contains(fold(words[i])) && openers.contains(fold(words[i - 1])) {
            return words[(i + 1)...].joined(separator: " ")
        }
        return nil
    }

    /// "Hey Jarvis, stop" stops the running task on this Mac, with no model.
    public static func isCancel(_ request: String) -> Bool {
        let t = request.split(whereSeparator: \.isWhitespace).map(fold).filter { !$0.isEmpty }.joined(separator: " ")
        return cancels.contains(t)
    }
}

/// One listening run: waits for the phrase, then collects the request until
/// the speaker pauses.
public struct WakeSession: Equatable, Sendable {
    public enum Event: Equatable, Sendable {
        case woke
        case request(String)
        case stop
        /// The phrase was said and nothing for Jarvis followed it.
        case gaveUp
    }

    /// A pause this long ends the request.
    public static let endPause: TimeInterval = 1.4
    /// Nothing said after the phrase for this long: back to waiting.
    public static let silence: TimeInterval = 8
    /// The same after just "Hey", which is easier to say by accident.
    public static let silenceAfterHey: TimeInterval = 5
    /// The longest request.
    public static let longest: TimeInterval = 45
    /// Quiet this long before "Hey" makes it the start of something new.
    public static let newSpeech: TimeInterval = 0.7

    /// "Hey" alone wakes it, not only "Hey Jarvis".
    public let heyAlone: Bool
    public private(set) var awake = false
    private var wokeAt: TimeInterval = 0
    private var changedAt: TimeInterval = 0
    /// Finished pieces: the on-device recognizer can start its transcript
    /// over after a pause, which must not lose what was already said.
    private var kept = ""
    private var current = ""
    /// Woken by "Hey" alone, and where that word is in the transcript.
    private var byHey = false
    private var heyAt: Int?
    /// While waiting: the last transcript, and which word began the newest speech.
    private var last = ""
    private var lastAt: TimeInterval = -.infinity
    private var start = 0

    public init(heyAlone: Bool = false) { self.heyAlone = heyAlone }

    public var request: String {
        [kept, current].filter { !$0.isEmpty }.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The transcript so far, each time the recognizer changes it.
    public mutating func heard(_ transcript: String, now: TimeInterval) -> Event? {
        awake ? heardRequest(transcript, now: now) : heardWaiting(transcript, now: now)
    }

    private mutating func heardWaiting(_ transcript: String, now: TimeInterval) -> Event? {
        let words = WakePhrase.words(transcript), before = WakePhrase.words(last).count
        if words.count < before {
            start = 0  // started over
        } else if transcript != last, now - lastAt >= Self.newSpeech {
            start = before
        }
        if transcript != last {
            last = transcript
            lastAt = now
        }
        if let after = WakePhrase.request(in: transcript) {
            return wake(after, now: now)
        }
        guard heyAlone else { return nil }
        // One earlier too: the recognizer may join two older words.
        for i in [start, start - 1] where words.indices.contains(i) && WakePhrase.heys.contains(WakePhrase.fold(words[i])) {
            byHey = true
            heyAt = i
            return wake(WakePhrase.afterHey(words[(i + 1)...]), now: now)
        }
        return nil
    }

    private mutating func wake(_ after: String, now: TimeInterval) -> Event {
        awake = true
        wokeAt = now
        changedAt = now
        kept = ""
        current = after
        return .woke
    }

    private mutating func heardRequest(_ transcript: String, now: TimeInterval) -> Event? {
        var after = WakePhrase.request(in: transcript)
        if after == nil, let h = heyAt {
            let words = WakePhrase.words(transcript)
            if let i = [h, h - 1, h + 1].first(where: {
                words.indices.contains($0) && (WakePhrase.heys.contains(WakePhrase.fold(words[$0])) || WakePhrase.fold(words[$0]) == "hay")
            }) {
                after = WakePhrase.afterHey(words[(i + 1)...])
            } else if now - changedAt < Self.newSpeech {
                // Corrected at once to another word ("Hayden said"): it was never "Hey".
                sleep()
                return .gaveUp
            } else {
                heyAt = nil  // started over after a pause: all of it is the request
            }
        }
        let next = after ?? transcript
        guard next != current else { return nil }
        if after == nil, Self.startedOver(from: current, to: next) {
            kept = request
        }
        current = next
        changedAt = now
        return nil
    }

    private mutating func sleep() { self = WakeSession(heyAlone: heyAlone) }

    /// The recognizer was replaced mid-request: its next transcript is new text.
    public mutating func transcriptRestarted() {
        kept = request
        current = ""
        heyAt = nil
    }

    /// Called a few times a second while listening.
    public mutating func tick(now: TimeInterval) -> Event? {
        guard awake else { return nil }
        let said = request
        if said.isEmpty {
            guard now - wokeAt >= (byHey ? Self.silenceAfterHey : Self.silence) else { return nil }
            sleep()
            return .gaveUp
        }
        guard now - changedAt >= Self.endPause || now - wokeAt >= Self.longest else { return nil }
        let smallTalk = byHey && WakePhrase.isSmallTalk(said)
        sleep()
        if smallTalk { return .gaveUp }
        return WakePhrase.isCancel(said) ? .stop : .request(said)
    }

    /// A much shorter transcript with another first word is a new one, not a
    /// correction of the old.
    static func startedOver(from old: String, to new: String) -> Bool {
        let a = old.split(whereSeparator: \.isWhitespace), b = new.split(whereSeparator: \.isWhitespace)
        guard let x = a.first, let y = b.first else { return false }
        return b.count < a.count && WakePhrase.fold(x) != WakePhrase.fold(y)
    }
}
