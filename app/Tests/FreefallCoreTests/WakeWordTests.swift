import FreefallCore
import Testing

@Suite struct WakeWordTests {
    @Test func wakePhraseFindsTheRequest() {
        #expect(WakePhrase.request(in: "Hey Jarvis open Safari") == "open Safari")
        #expect(WakePhrase.request(in: "so anyway hey, Jarvis, what's on my screen?") == "what's on my screen?")
        #expect(WakePhrase.request(in: "Oye Yarvis abre mis descargas") == "abre mis descargas")
        #expect(WakePhrase.request(in: "Hey Jarvis") == "")
        #expect(WakePhrase.request(in: "Hey Jarvis open mail hey Jarvis open notes") == "open notes")
    }

    @Test func otherTalkDoesNotWakeIt() {
        #expect(WakePhrase.request(in: "I am building Jarvis today") == nil)
        #expect(WakePhrase.request(in: "hey what are you doing") == nil)
        #expect(WakePhrase.request(in: "Jarvis") == nil)
        var s = WakeSession()
        #expect(s.heard("we watched a movie", now: 0) == nil)
        #expect(s.tick(now: 100) == nil)
    }

    @Test func oneBreathRequestEndsAtThePause() {
        var s = WakeSession()
        #expect(s.heard("Hey Jarvis", now: 0) == .woke)
        #expect(s.heard("Hey Jarvis open", now: 0.4) == nil)
        #expect(s.heard("Hey Jarvis open Safari", now: 0.8) == nil)
        #expect(s.tick(now: 1.5) == nil)
        #expect(s.tick(now: 2.3) == .request("open Safari"))
        #expect(!s.awake)
    }

    @Test func requestAfterAPauseWithARestartedTranscript() {
        var s = WakeSession()
        #expect(s.heard("Hey Jarvis", now: 0) == .woke)
        #expect(s.tick(now: 3) == .ready)
        #expect(s.heard("find my tax files", now: 3.2) == nil)
        #expect(s.heard("and", now: 4.0) == nil)
        #expect(s.heard("and open them", now: 4.4) == nil)
        #expect(s.tick(now: 6) == .request("find my tax files and open them"))
    }

    @Test func correctionsReplaceWords() {
        var s = WakeSession()
        #expect(s.heard("Hey Jarvis open sofa", now: 0) == .woke)
        #expect(s.heard("Hey Jarvis open Safari", now: 0.3) == nil)
        #expect(s.tick(now: 2) == .request("open Safari"))
    }

    @Test func silenceGivesUpAndStopStops() {
        var s = WakeSession()
        #expect(s.heard("Hey Jarvis", now: 0) == .woke)
        #expect(s.tick(now: 1) == .ready)
        #expect(s.tick(now: 9) == .gaveUp)
        #expect(s.heard("Hey Jarvis, stop!", now: 10) == .woke)
        #expect(s.tick(now: 12) == .stop)
        #expect(WakePhrase.isCancel("Olvídalo."))
        #expect(!WakePhrase.isCancel("stop the music"))
    }

    @Test func aNewRecognizerKeepsWhatWasSaid() {
        var s = WakeSession()
        #expect(s.heard("Hey Jarvis open", now: 0) == .woke)
        s.transcriptRestarted()
        #expect(s.heard("the downloads folder please", now: 0.5) == nil)
        #expect(s.tick(now: 2) == .request("open the downloads folder please"))
    }

    // MARK: Just "Jarvis"

    @Test func theNameAndTheRequestInOneBreath() {
        var s = WakeSession(nameAlone: true)
        #expect(s.heard("Jarvis", now: 0) == .woke)
        #expect(s.heard("Jarvis open", now: 0.4) == nil)
        #expect(s.heard("Jarvis open calculator", now: 0.8) == nil)
        #expect(s.tick(now: 1.5) == nil)
        #expect(s.tick(now: 2.3) == .request("open calculator"))
    }

    @Test func heAnswersThenHearsTheRequest() {
        var s = WakeSession(nameAlone: true)
        #expect(s.heard("Jarvis", now: 0) == .woke)
        #expect(s.tick(now: 0.5) == nil)
        #expect(s.tick(now: 1) == .ready)
        #expect(s.tick(now: 1.2) == nil)  // once
        // His own voice comes back through the microphone: not a request.
        #expect(s.heard("Jarvis yes", now: 1.4) == nil)
        #expect(s.heard("Jarvis yes sir", now: 1.6) == nil)
        #expect(s.tick(now: 4) == nil)
        #expect(s.heard("Jarvis yes sir open Safari", now: 4.5) == nil)
        #expect(s.tick(now: 6) == .request("open Safari"))
    }

    @Test func theAnswerInANewTranscriptIsDroppedToo() {
        var s = WakeSession(nameAlone: true)
        #expect(s.heard("Hey Jarvis", now: 0) == .woke)
        #expect(s.tick(now: 1) == .ready)
        s.transcriptRestarted()
        #expect(s.heard("Yes sir", now: 1.8) == nil)
        #expect(s.tick(now: 4) == nil)
        s.transcriptRestarted()
        #expect(s.heard("close the Walmart tab", now: 5) == nil)
        #expect(s.tick(now: 6.5) == .request("close the Walmart tab"))
    }

    @Test func calledAndThenNothing() {
        var s = WakeSession(nameAlone: true)
        #expect(s.heard("Jarvis", now: 0) == .woke)
        #expect(s.tick(now: 1) == .ready)
        #expect(s.tick(now: 8.9) == nil)
        #expect(s.tick(now: 9) == .gaveUp)
    }

    @Test func heyAloneNoLongerWakesIt() {
        for said in ["Hey does your mom have any tamales left to sell", "Hey sister I'm here", "Hey open calculator"] {
            var s = WakeSession(nameAlone: true)
            #expect(s.heard(said, now: 0) == nil)
        }
        var s = WakeSession(nameAlone: true)
        #expect(s.heard("Hey Jarvis open Notes", now: 0) == .woke)
        #expect(s.tick(now: 2) == .request("open Notes"))
    }

    @Test func talkAboutJarvisIsNotARequest() {
        var s = WakeSession(nameAlone: true)
        #expect(s.heard("I am building Jarvis on my Mac", now: 0) == nil)
        #expect(s.heard("I am building Jarvis on my Mac Jarvis open Notes", now: 2) == .woke)
        #expect(s.tick(now: 3.5) == .request("open Notes"))
        var about = WakeSession(nameAlone: true)
        #expect(about.heard("Jarvis is working great", now: 0) == .woke)
        #expect(about.tick(now: 1.5) == .gaveUp)
        #expect(about.nameAlone && !about.awake)
        var off = WakeSession()
        #expect(off.heard("Jarvis open calculator", now: 0) == nil)
    }

    @Test func aWordCorrectedAwayFromTheNameIsDropped() {
        var s = WakeSession(nameAlone: true)
        #expect(s.heard("Jarvis", now: 0) == .woke)
        #expect(s.heard("Service said", now: 0.2) == .gaveUp)
    }

    @Test func jarvisStop() {
        var s = WakeSession(nameAlone: true)
        #expect(s.heard("Jarvis stop", now: 0) == .woke)
        #expect(s.tick(now: 1.5) == .stop)
    }
}
