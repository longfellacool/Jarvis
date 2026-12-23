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
        /// The phrase was said and nothing followed it.
        case gaveUp
    }

    /// A pause this long ends the request.
    public static let endPause: TimeInterval = 1.4
    /// Nothing said after the phrase for this long: back to waiting.
    public static let silence: TimeInterval = 8
    /// The longest request.
    public static let longest: TimeInterval = 45

    public private(set) var awake = false
    private var wokeAt: TimeInterval = 0
    private var changedAt: TimeInterval = 0
    /// Finished pieces: the on-device recognizer can start its transcript
    /// over after a pause, which must not lose what was already said.
    private var kept = ""
    private var current = ""

    public init() {}

    public var request: String {
        [kept, current].filter { !$0.isEmpty }.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The transcript so far, each time the recognizer changes it.
    public mutating func heard(_ transcript: String, now: TimeInterval) -> Event? {
        let after = WakePhrase.request(in: transcript)
        if !awake {
            guard let after else { return nil }
            awake = true
            wokeAt = now
            changedAt = now
            kept = ""
            current = after
            return .woke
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

    /// The recognizer was replaced mid-request: its next transcript is new text.
    public mutating func transcriptRestarted() {
        kept = request
        current = ""
    }

    /// Called a few times a second while listening.
    public mutating func tick(now: TimeInterval) -> Event? {
        guard awake else { return nil }
        let said = request
        if said.isEmpty {
            guard now - wokeAt >= Self.silence else { return nil }
            self = WakeSession()
            return .gaveUp
        }
        guard now - changedAt >= Self.endPause || now - wokeAt >= Self.longest else { return nil }
        self = WakeSession()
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
