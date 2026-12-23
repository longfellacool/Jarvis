import AVFoundation
import Testing
@testable import FreefallClient

@Suite struct PapaVoiceTests {
    @Test func papaIsFirstInTheList() {
        #expect(SystemSpeech.voices.first?.id == Papa.id)
        #expect(SystemSpeech.voices.filter { $0.id == Papa.id }.count == 1)
    }

    @Test func papaSpeaksLowerInABritishVoice() throws {
        let u = try #require(SystemSpeech(voice: Papa.id).utterance("Good evening."))
        #expect(u.pitchMultiplier == Papa.pitch)
        print("PAPA-BASE", u.voice?.name ?? "none", u.voice?.language ?? "-", u.voice?.quality.rawValue ?? 0)
        if let v = u.voice { #expect(v.language == "en-GB") }
    }

    @Test func otherVoicesAreUnchanged() throws {
        #expect(try #require(SystemSpeech().utterance("Hi")).pitchMultiplier == 1)
    }
}
