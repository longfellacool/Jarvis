import AppKit
import FreefallClient
import FreefallCore

/// "Hey Jarvis": the always-on listener and what it starts. The sound is
/// recognized on this Mac; only the request after the phrase is sent, as text,
/// the same way a typed request is.
extension AppState {
    /// Listens only when it is on, setup is finished, and nothing else holds
    /// the microphone (push to talk, Live).
    var wakeShouldRun: Bool { wakeWordOn && onboarded && disclosureAccepted && !listening && !live && !quietSessions }

    /// On launch. Keeps the listener in step with the settings and the other
    /// microphone uses: checked twice a second, cheap when nothing changed.
    func startWakeWord() {
        BrowserControl.shared.watch()
        wake.onEvent = { [weak self] in self?.wakeEvent($0) }
        wake.onProblem = { [weak self] p in
            self?.wakeProblem = p?.words
            JarvisLog.add(p.map { "listening problem: \($0.words)" } ?? "listening")
            // Not permanent (a busy or unplugged microphone): try again later.
            self?.wakeRetry = p == nil ? nil : Date().addingTimeInterval(p == .audio ? 5 : 60)
        }
        wakeTimer?.invalidate()
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.syncWakeWord() }
        RunLoop.main.add(t, forMode: .common)
        wakeTimer = t
        // After sleep the microphone engine can be dead without an error.
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil,
                                                          queue: .main) { [weak self] _ in self?.wake.stop() }
    }

    func syncWakeWord() {
        let key = "\(voiceLanguage)|\(companion.microphoneUID ?? "")|\(wakeOnHey)"
        if wake.running, !wakeShouldRun || key != wakeKey { wake.stop() }
        guard wakeShouldRun, !wake.running, !wakeAsking else { return }
        if key == wakeKey, let at = wakeRetry, Date() < at { return }
        wakeKey = key
        wakeRetry = nil
        wakeAsking = true
        Task { @MainActor [weak self] in
            let problem = await WakeListener.authorize()
            guard let self else { return }
            self.wakeAsking = false
            if let problem {
                self.wake.onProblem?(problem)
            } else if self.wakeShouldRun {
                self.wake.heyAlone = self.wakeOnHey
                self.wake.start(locale: SpeechFallback.locale(voiceLanguage: self.voiceLanguage), deviceID: self.chosenMicrophone)
            }
        }
    }

    func setWakeWord(_ on: Bool) {
        wakeWordOn = on
        wakeRetry = nil
        if !on { wakeProblem = nil }
        syncWakeWord()
    }

    /// Said in the chosen voice, when Speak replies is on.
    func speakLine(_ text: String) {
        if voiceOn, !quietSessions { playTestReply(text) }
    }

    var recentSite: String? {
        guard let (name, at) = lastSite, Date().timeIntervalSince(at) < 300 else { return nil }
        return name
    }

    /// Tabs, scrolling and the like, in the browser itself: no AI, no credits.
    /// False: not a browsing command, or no browser to do it in.
    func browseDirectly(_ text: String) -> Bool {
        guard !quietSessions, forcedMode == nil, sharedApp == nil || captureMode != .app,
              mode == .background || mode == .drive, let action = BrowserCommand.parse(text) else { return false }
        let browser = BrowserControl.shared
        guard let app = browser.browser(for: action) else {
            if action.needsBrowserInFront { return false }
            finishBrowsing(.failed("No browser is open."))
            return true
        }
        overlay.model.set(state: .thinking)
        browser.run(action, in: app) { [weak self] outcome in
            guard let self else { return }
            JarvisLog.add("browser \(action) in \(app.localizedName ?? "?"): \(outcome)")
            // "Go to the Walmart tab" with no such tab: open the site instead.
            if case .notFound(let name) = outcome, case .switchTo = action, self.openDirectly("open \(name)") { return }
            self.finishBrowsing(outcome)
        }
        return true
    }

    private func finishBrowsing(_ outcome: BrowserControl.Outcome) {
        switch outcome {
        case .done(let line):
            overlay.model.set(state: .idle)
            overlay.model.say(line)
            speakLine(line)
        case .notFound(let name):
            let line = "I can't find a \(name) tab."
            notify(CompanionNotice(short: "No \(name) tab", full: line), state: .error)
            speakLine(line)
        case .failed(let line):
            notify(CompanionNotice(short: "That did not work", full: line), state: .error)
            speakLine(line)
        }
    }

    /// Opens an app, a folder or a website itself: no brain, no AI and no
    /// permission needed. False: not that kind of request, or nothing here
    /// has that name.
    func openDirectly(_ text: String) -> Bool {
        guard !quietSessions, forcedMode == nil, sharedApp == nil || captureMode != .app,
              mode == .background || mode == .drive,
              let name = EverydayOpen.target(text, lastSite: recentSite), let target = DirectOpen.resolve(name) else { return false }
        let label = DirectOpen.label(target)
        overlay.model.set(state: .thinking)
        DirectOpen.open(target) { [weak self] problem in
            guard let self else { return }
            JarvisLog.add("open \(label): \(problem ?? "ok")")
            if problem == nil {
                // "Go to walmart.com", then "search for dog food": search there.
                // Opening an app in between does not end that; five minutes does.
                if case .link(let url, _) = target { self.lastSite = (url.host.flatMap(EverydayOpen.searchable), Date()) }
            }
            if let problem {
                self.notify(CompanionNotice(short: "Could not open \(label)", full: "Could not open \(label): \(problem)"), state: .error)
                self.speakLine("I could not open \(label).")
            } else {
                self.overlay.model.set(state: .idle)
                self.overlay.model.say("Opening \(label)")
                self.speakLine("Opening \(label).")
            }
        }
        return true
    }

    private func wakeEvent(_ e: WakeSession.Event) {
        // A pending confirmation is answered by hand only: showing Listening
        // over it would answer it no.
        let free = overlay.model.state == .idle || overlay.model.state == .listening
        switch e {
        case .woke:
            session?.stopSpeaking()
            testVoice?.stop()
            JarvisLog.add("woke")
            NSSound(named: "Tink")?.play()
            if free { overlay.model.set(state: .listening) }
        case .request(let text):
            JarvisLog.add("heard: \(text) [mode \(mode.rawValue)]")
            overlay.model.transcript(text)
            if overlay.model.state == .listening { overlay.model.set(state: .thinking) }
            NSSound(named: "Pop")?.play()
            ask(text)
        case .stop:
            stop()
        case .gaveUp:
            if overlay.model.state == .listening { overlay.model.set(state: .idle) }
        }
    }
}
