import XCTest
@testable import NodalGlass

/// Share links use the web app's format, so links go both ways between the phone and the website.
final class SetupLinkTests: XCTestCase {
    private let site = "https://cryptix-security.github.io/fun-nodal-standing-wave/"

    func testTheStartingSetupIsTheBareAddress() {
        let d = Settings()
        XCTAssertEqual(SetupLink.url(settings: d, defaults: d, mode: .voices, pattern: 0).absoluteString, site)
    }

    func testOnlyWhatChangedIsWritten() {
        let d = Settings()
        var s = d
        Preset.all.first { $0.id == "calm" }!.apply(&s)
        // What the website writes for its own Calm 528 Hz preset. 528 is already the starting frequency, so it is left out.
        XCTAssertEqual(SetupLink.url(settings: s, defaults: d, mode: .voices, pattern: 0).absoluteString,
                       site + "#scale=major-penta&pace=0.7&reverb=0.6&tuning=freq&intonation=just&holdDrone=true&rotation=6&shimmer=0.6")
        // Settings that are not part of a setup never travel.
        s.volume = 0.2; s.readout = true; s.frame = .shorts; s.beatLevel = 0.9
        XCTAssertFalse(SetupLink.url(settings: s, defaults: d, mode: .voices, pattern: 0).absoluteString.contains("volume"))
    }

    func testVoicesColorsModeAndPattern() {
        let d = Settings()
        var s = d
        s.voices = [true, false, true, false]
        s.colors[1] = "#AABBCC"
        s.rotation = -6
        let url = SetupLink.url(settings: s, defaults: d, mode: .explore, pattern: 6).absoluteString
        XCTAssertEqual(url, site + "#rotation=-6&voices=1010&colors=8b83e8-aabbcc-f2c66b-e0605a-d9cbb0&mode=explore&pattern=7")
        let back = SetupLink.read(url, base: d)
        XCTAssertEqual(back?.mode, .explore)
        XCTAssertEqual(back?.pattern, 6)
        XCTAssertEqual(back?.settings.voices, s.voices)
        XCTAssertEqual(back?.settings.colors.map { $0.lowercased() }, s.colors.map { $0.lowercased() })
        XCTAssertEqual(back?.settings.rotation, -6)
    }

    func testEverySettingSurvivesTheRoundTrip() {
        let d = Settings()
        var s = d
        s.scale = .hirajoshi; s.root = 2; s.timbre = .reed; s.pace = 1.6; s.reverb = 0.12; s.tuning = .a440
        s.freq = 417.25; s.intonation = .just; s.holdDrone = true; s.plate = .m6; s.zoom = 2.05; s.rotation = 33
        s.shimmer = 2.3; s.glass = 0.45; s.lines = 7.5; s.sand = true; s.zeros = 30; s.binaural = true; s.beat = 6.5
        let url = SetupLink.url(settings: s, defaults: d, mode: .primes, pattern: 0)
        let back = SetupLink.read(url.absoluteString, base: d)
        XCTAssertEqual(back?.settings, s)
        XCTAssertEqual(back?.mode, .primes)
    }

    func testReadsALinkFromTheWebsite() {
        var base = Settings()
        base.volume = 0.25
        let text = "Try this: https://cryptix-security.github.io/fun-nodal-standing-wave/#scale=riemann&timbre=sine&pace=0.7&reverb=0.55&voices=1110 sounds great"
        let setup = SetupLink.read(text, base: base)
        XCTAssertEqual(setup?.settings.scale, .riemann)
        XCTAssertEqual(setup?.settings.timbre, .sine)
        XCTAssertEqual(setup?.settings.pace, 0.7)
        XCTAssertEqual(setup?.settings.voices, [true, true, true, false])
        XCTAssertEqual(setup?.settings.volume, 0.25, "the listening level is not part of a link")
        XCTAssertEqual(setup?.mode, .voices)
    }

    func testBadLinksAreHandledSafely() {
        let d = Settings()
        XCTAssertNil(SetupLink.read("hello", base: d))
        XCTAssertNil(SetupLink.read("https://example.com/", base: d))
        XCTAssertNil(SetupLink.read("https://example.com/#top", base: d), "a link with no settings in it")
        // Values outside what the app allows are pulled back into range, and nonsense is ignored.
        let odd = SetupLink.read("#pace=99&zoom=-4&scale=banana&root=40&freq=5&zeros=7&plate=square&pattern=99&mode=weird", base: d)
        XCTAssertEqual(odd?.settings.pace, 2)
        XCTAssertEqual(odd?.settings.zoom, 0.6)
        XCTAssertEqual(odd?.settings.scale, d.scale)
        XCTAssertEqual(odd?.settings.root, d.root)
        XCTAssertEqual(odd?.settings.freq, d.freq)
        XCTAssertEqual(odd?.settings.zeros, d.zeros)
        XCTAssertEqual(odd?.settings.plate, .square)
        XCTAssertEqual(odd?.pattern, 0)
        XCTAssertEqual(odd?.mode, .voices)
    }
}
