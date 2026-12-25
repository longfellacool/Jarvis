import AVFoundation
import FreefallCore
import Foundation
import Speech

/// Keeps the microphone open and waits for "Jarvis". All recognition runs
/// on this Mac (`requiresOnDeviceRecognition`): the sound never leaves it and
/// is never saved. Only the words after the phrase are handed on, as text.
/// Main thread only, except the microphone callback.
public final class WakeListener {
    public enum Problem: Error, Equatable {
        case microphone, speechPermission, language(String), audio

        public var words: String {
            switch self {
            case .microphone: return "Allow the microphone for Jarvis in System Settings > Privacy & Security > Microphone."
            case .speechPermission: return "Allow Jarvis in System Settings > Privacy & Security > Speech Recognition."
            case .language(let l): return "This Mac cannot recognize \(l) without the internet yet. Turn on Dictation for it in System Settings > Keyboard, or pick another language."
            case .audio: return "The microphone could not start. Jarvis tries again by itself."
            }
        }
    }

    public var onEvent: ((WakeSession.Event) -> Void)?
    public var onProblem: ((Problem?) -> Void)?
    public private(set) var running = false
    /// Just "Jarvis" wakes it too. Takes effect at the next start.
    public var nameAlone = false

    /// A recognition request is replaced this often, so it never grows without end.
    static let renewAfter: TimeInterval = 50

    private let mic = MicStreamer()
    private var recognizer: SFSpeechRecognizer?
    private var task: SFSpeechRecognitionTask?
    private let lock = NSLock()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var session = WakeSession()
    private var timer: Timer?
    private var startedAt: TimeInterval = 0
    private var heardAt: TimeInterval = 0
    /// Drops callbacks of a request that was already replaced.
    private var generation = 0
    private var retryAt: TimeInterval?
    private var failures = 0

    public init() {}

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    /// Speech Recognition and microphone permission, asked once by macOS.
    public static func authorize() async -> Problem? {
        guard await AppleOnDeviceSpeech().authorize() else { return .speechPermission }
        switch MicStreamer.permission {
        case .authorized: return nil
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .audio) ? nil : .microphone
        default: return .microphone
        }
    }

    public func start(locale: Locale, deviceID: UInt32?) {
        guard !running else { return }
        guard let r = SFSpeechRecognizer(locale: locale), r.supportsOnDeviceRecognition else {
            onProblem?(.language(Locale.current.localizedString(forIdentifier: locale.identifier) ?? locale.identifier))
            return
        }
        recognizer = r
        mic.deviceID = deviceID
        mic.onChunk = { [weak self] pcm in
            guard let self, let buffer = AppleOnDeviceSpeech.buffer(pcm) else { return }
            self.lock.lock()
            self.request?.append(buffer)
            self.lock.unlock()
        }
        do { try mic.start() } catch {
            onProblem?(.audio)
            return
        }
        running = true
        failures = 0
        onProblem?(nil)
        renew()
        let t = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    public func stop() {
        guard running else { return }
        running = false
        timer?.invalidate()
        timer = nil
        endRequest()
        mic.stop()
        session = WakeSession(nameAlone: nameAlone)
        retryAt = nil
    }

    private func endRequest() {
        generation += 1
        lock.lock()
        let old = request
        request = nil
        lock.unlock()
        old?.endAudio()
        task?.cancel()
        task = nil
    }

    private func renew(keepSession: Bool = false) {
        endRequest()
        retryAt = nil
        if keepSession { session.transcriptRestarted() } else { session = WakeSession(nameAlone: nameAlone) }
        guard running, let recognizer else { return }
        let r = SFSpeechAudioBufferRecognitionRequest()
        r.requiresOnDeviceRecognition = true
        r.shouldReportPartialResults = true
        r.contextualStrings = ["Jarvis", "Hey Jarvis", "Oye Jarvis"]
        startedAt = now
        heardAt = now
        let gen = generation
        task = recognizer.recognitionTask(with: r) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let ended = error != nil || result?.isFinal == true
            DispatchQueue.main.async { self?.recognized(text, ended: ended, failed: error != nil, generation: gen) }
        }
        lock.lock()
        request = r
        lock.unlock()
    }

    private func recognized(_ text: String?, ended: Bool, failed: Bool, generation gen: Int) {
        guard running, gen == generation else { return }
        if let text, !text.isEmpty {
            failures = 0
            heardAt = now
            if let e = session.heard(text, now: now) { onEvent?(e) }
        }
        guard running, gen == generation, ended else { return }
        // Silence ends a request with an error, which is normal. Repeated
        // failures wait longer each time instead of spinning.
        if failed { failures += 1 }
        retryAt = now + min(10, 0.3 * Double(max(1, failures)))
    }

    private func tick() {
        guard running else { return }
        if let e = session.tick(now: now) {
            // Still listening for the request: nothing starts over.
            if e == .ready {
                onEvent?(e)
                return
            }
            renew()
            onEvent?(e)
            return
        }
        if let at = retryAt, now >= at {
            // Woken and waiting for the request: only the recognizer is new.
            renew(keepSession: session.awake)
            return
        }
        if !session.awake, now - startedAt >= Self.renewAfter, now - heardAt >= 1 { renew() }
    }
}
