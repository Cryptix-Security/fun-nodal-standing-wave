import XCTest
@testable import NodalGlass

/// Primes mode's mathematics: the zeros it finds, and whether their summed wave really peaks at the primes.
final class PrimesTests: XCTestCase {
    func testFindsTheFirstThousandZeros() {
        let z = Primes.zeros
        XCTAssertEqual(z.count, 1000)
        XCTAssertEqual(Array(z.prefix(16)), Tables.zeros, "the first 16 come from the table")
        // Published heights of the 17th, 18th, 100th, 500th and 1,000th zeros.
        XCTAssertEqual(z[16], 69.546402, accuracy: 0.02)
        XCTAssertEqual(z[17], 72.067158, accuracy: 0.02)
        XCTAssertEqual(z[99], 236.524230, accuracy: 0.02)
        XCTAssertEqual(z[499], 811.184359, accuracy: 0.02)
        XCTAssertEqual(z[999], 1419.422481, accuracy: 0.02)
        XCTAssertEqual(z, z.sorted(), "in rising order")
    }

    func testPrimePowers() {
        XCTAssertNil(Primes.primePower(1))
        XCTAssertNil(Primes.primePower(6))
        XCTAssertNil(Primes.primePower(100))
        XCTAssertEqual(Primes.primePower(7)?.p, 7)
        XCTAssertEqual(Primes.primePower(64)?.p, 2)
        XCTAssertEqual(Primes.primePower(64)?.k, 6)
        XCTAssertEqual(Primes.primePower(81)?.k, 4)
        XCTAssertEqual(Primes.numberLabel(7), "7, a prime")
        XCTAssertEqual(Primes.numberLabel(8), "8 = 2³, a power of the prime 2")
        XCTAssertEqual(Primes.numberLabel(6), "6, which is not a prime or a prime power")
        XCTAssertEqual(Primes.grouped(1000), "1,000")
        XCTAssertEqual(Primes.zerosWord(1), "one Riemann zero")
        XCTAssertEqual(Primes.zerosWord(300), "300 Riemann zeros")
    }

    func testAThousandZerosFindThePrimes() {
        let wave = Primes.Wave(zeroCount: 1000)
        XCTAssertEqual(wave.total, 35, "25 primes and 10 prime powers from 2 to 100")
        XCTAssertGreaterThanOrEqual(wave.found, 33, "the wave finds nearly all of them")
        XCTAssertGreaterThanOrEqual(Double(wave.onTarget), Double(wave.peaks.count) * 0.9, "and nearly every peak is on one")
        // The first peaks are 2, 3, 4, 5, 7, 8, 9, 11, 13: each prime and prime power in turn.
        XCTAssertEqual(wave.peaks.prefix(9).map(\.nearest), [2, 3, 4, 5, 7, 8, 9, 11, 13])
        for p in wave.peaks.prefix(9) { XCTAssertEqual(p.x, Double(p.nearest), accuracy: 0.05) }
        // A prime reads about 1, and a square of a prime about a half.
        XCTAssertEqual(Double(wave.maxValue(from: 6.9, to: 7.1) ?? 0), 1, accuracy: 0.25)
        XCTAssertEqual(Double(wave.maxValue(from: 8.9, to: 9.1) ?? 0), 0.5, accuracy: 0.2)
        XCTAssertLessThan(abs(Double(wave.maxValue(from: 5.9, to: 6.1) ?? 1)), 0.2, "6 is neither, so the wave is flat there")
        XCTAssertNil(wave.maxValue(from: 101, to: 102))
        XCTAssertTrue(wave.summary.hasPrefix("From 2 to 100, the wave from 1,000 Riemann zeros has"))
    }

    func testOneZeroIsOnlyASmoothWave() {
        let wave = Primes.Wave(zeroCount: 1)
        XCTAssertLessThan(wave.found, 10, "one wave cannot find many primes")
        XCTAssertLessThan(Primes.Wave(zeroCount: 10).found, Primes.Wave(zeroCount: 300).found, "more zeros find more primes")
    }

    func testBuildingTheWaveIsQuick() {
        _ = Primes.zeros
        let start = Date()
        _ = Primes.Wave(zeroCount: 1000)
        XCTAssertLessThan(Date().timeIntervalSince(start), 1.5, "the slider must not hang the app")
    }
}
