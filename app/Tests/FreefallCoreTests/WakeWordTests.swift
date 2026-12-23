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
        #expect(s.tick(now: 3) == nil)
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
        #expect(s.tick(now: 7.9) == nil)
        #expect(s.tick(now: 8) == .gaveUp)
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
}
