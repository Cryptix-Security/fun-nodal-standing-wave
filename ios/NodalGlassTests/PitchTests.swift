import XCTest
@testable import NodalGlass

/// The pitch maths must give the same frequencies as the web app.
final class PitchTests: XCTestCase {
    func testKeyNoteFrequency() {
        var s = Settings()
        XCTAssertEqual(s.baseFreq, 108, accuracy: 1e-9, "default: A = 432 Hz, key of A")
        s.tuning = .a440
        XCTAssertEqual(s.baseFreq, 110, accuracy: 1e-9)
        s.root = 0
        XCTAssertEqual(s.baseFreq, 130.8128, accuracy: 1e-3, "C is three semitones above A")
        s.root = 4
        XCTAssertEqual(s.baseFreq, 82.4069, accuracy: 1e-3, "E folds down, five semitones below A")
    }

    func testBuiltOnAFrequencyFoldsIntoTheDroneOctave() {
        var s = Settings()
        s.tuning = .freq
        for (typed, base) in [(528.0, 132.0), (963.0, 120.375), (174.0, 174.0), (20.0, 160.0), (180.0, 90.0), (432.0, 108.0)] {
            s.freq = typed
            XCTAssertEqual(s.baseFreq, base, accuracy: 1e-9, "\(typed) Hz")
        }
    }

    func testScaleSteps() {
        var s = Settings()
        s.tuning = .a440
        XCTAssertEqual(s.degFreq(0), 110, accuracy: 1e-9)
        XCTAssertEqual(s.degFreq(5), 220, accuracy: 1e-9, "minor pentatonic repeats after five steps")
        XCTAssertEqual(s.degFreq(3), 110 * pow(2, 7.0 / 12), accuracy: 1e-9)
        XCTAssertEqual(s.degFreq(15), 880, accuracy: 1e-9)
        s.intonation = .just
        XCTAssertEqual(s.degFreq(3), 165, accuracy: 1e-9, "a just fifth is 3:2")
        XCTAssertEqual(s.degFreq(6), 264, accuracy: 1e-9, "a just minor third, an octave up, is 6:5 × 2")
        s.scale = .plate
        XCTAssertEqual(s.degFreq(0), 110, accuracy: 1e-9)
        XCTAssertEqual(s.degFreq(15), 110 * 53 / 5, accuracy: 1e-9, "mode (2,7): (4 + 49) / 5")
        s.scale = .riemann
        XCTAssertEqual(s.degFreq(1), 110 * 21.022040 / 14.134725, accuracy: 1e-9)
    }

    func testBinauralPair() {
        var s = Settings()
        XCTAssertEqual(s.binauralFreqs.left, 216, accuracy: 1e-9, "key note, an octave above the drone")
        XCTAssertEqual(s.binauralFreqs.right, 226, accuracy: 1e-9, "higher by the 10 Hz beat rate")
        s.beat = 4.5
        XCTAssertEqual(s.binauralFreqs.right - s.binauralFreqs.left, 4.5, accuracy: 1e-9)
    }

    func testNoteNames() {
        var s = Settings()
        XCTAssertEqual(s.noteName(s.degFreq(0)), "A2", "named against A = 432")
        XCTAssertEqual(s.noteName(s.degFreq(1)), "C3")
        s.tuning = .freq
        XCTAssertEqual(s.noteName(s.baseFreq), "C3 +16¢", "132 Hz against A = 440")
        XCTAssertEqual(s.noteName(s.baseFreq, cents: false), "C3")
        s.freq = 432
        XCTAssertEqual(s.noteName(s.baseFreq), "A2 −32¢")
    }

    func testFrequencyFormatting() {
        XCTAssertEqual(Fmt.hz(108), "108 Hz")
        XCTAssertEqual(Fmt.hz(129.6), "129.6 Hz")
        XCTAssertEqual(Fmt.hz(432.04), "432 Hz")
        XCTAssertEqual(Fmt.percent(0.45), "45%")
    }

    func testSavedSettingsAreReadLeniently() throws {
        let json = ##"{"scale":"lydian","root":40,"pace":9,"timbre":"kazoo","voices":[true,false,true,true],"colors":["#112233","nope","#F2C66B","#E0605A","#D9CBB0"],"beat":"fast"}"##
        let s = try JSONDecoder().decode(Settings.self, from: Data(json.utf8))
        XCTAssertEqual(s.scale, .lydian)
        XCTAssertEqual(s.root, 9, "out of range goes back to the default")
        XCTAssertEqual(s.pace, 2, "too large is clamped")
        XCTAssertEqual(s.timbre, .organ, "an unknown tone goes back to the default")
        XCTAssertEqual(s.voices, [true, false, true, true])
        XCTAssertEqual(s.colors[0], "#112233")
        XCTAssertEqual(s.colors[1], Settings.defaultColors[1])
        XCTAssertEqual(s.beat, 10, "the wrong type goes back to the default")
    }
}
