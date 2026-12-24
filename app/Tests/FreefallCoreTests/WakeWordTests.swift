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

    // MARK: Just "Hey"

    @Test func heyAloneStartsARequest() {
        var s = WakeSession(heyAlone: true)
        #expect(s.heard("Hey", now: 0) == .woke)
        #expect(s.heard("Hey open", now: 0.3) == nil)
        #expect(s.heard("Hey open calculator", now: 0.7) == nil)
        #expect(s.tick(now: 2.2) == .request("open calculator"))
    }

    @Test func heyThenAPauseThenTheRequest() {
        var s = WakeSession(heyAlone: true)
        #expect(s.heard("Hey", now: 0) == .woke)
        #expect(s.heard("open Firefox", now: 1.5) == nil)
        #expect(s.tick(now: 3) == .request("open Firefox"))
        var again = WakeSession(heyAlone: true)
        #expect(again.heard("Hey", now: 0) == .woke)
        #expect(again.heard("Hey open Firefox", now: 1.5) == nil)
        #expect(again.tick(now: 3) == .request("open Firefox"))
    }

    @Test func theNameIsStillFineAfterHey() {
        for said in ["Hey Jarvis open Safari", "Hey Travis open Safari"] {
            var s = WakeSession(heyAlone: true)
            #expect(s.heard("Hey", now: 0) == .woke)
            #expect(s.heard(said, now: 0.5) == nil)
            #expect(s.tick(now: 2) == .request("open Safari"))
        }
    }

    @Test func heyMustStartNewSpeech() {
        var s = WakeSession(heyAlone: true)
        #expect(s.heard("and then he said", now: 0) == nil)
        #expect(s.heard("and then he said hey open the door", now: 0.3) == nil)
        // After a pause it is a new start, in the same transcript.
        #expect(s.heard("and then he said hey open the door hey open Notes", now: 2) == .woke)
        #expect(s.tick(now: 3.5) == .request("open Notes"))
    }

    @Test func heyToSomebodyElseIsDropped() {
        for said in ["Hey guys welcome back to the channel", "Hey how are you doing", "Hey Siri set a timer", "Hey what's up"] {
            var s = WakeSession(heyAlone: true)
            #expect(s.heard(said, now: 0) == .woke)
            #expect(s.tick(now: 1.5) == .gaveUp)
        }
    }

    @Test func aWordCorrectedAwayFromHeyIsDropped() {
        var s = WakeSession(heyAlone: true)
        #expect(s.heard("Hey", now: 0) == .woke)
        #expect(s.heard("Hayden said", now: 0.2) == .gaveUp)
        #expect(!s.awake && s.heyAlone)
    }

    @Test func heyStopAndSilence() {
        var s = WakeSession(heyAlone: true)
        #expect(s.heard("Hey stop", now: 0) == .woke)
        #expect(s.tick(now: 1.5) == .stop)
        #expect(s.heard("Hey", now: 10) == .woke)
        #expect(s.tick(now: 15) == .gaveUp)
        var off = WakeSession()
        #expect(off.heard("Hey open calculator", now: 0) == nil)
    }
}
