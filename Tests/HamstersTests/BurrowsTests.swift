@testable import Hamsters
import OpenKeypad
import XCTest

final class BurrowsTests: XCTestCase {
    private func at(_ s: Double) -> Date { Date(timeIntervalSince1970: 1000 + s) }

    /// One pair of eyes and one finger: takes a moment to spot each one, then `reach` seconds a hit, oldest first.
    private func play(from score: Int = 0, reach: Double, for limit: Double = 600) -> (game: Burrows, busiest: Int, bunnies: Int) {
        var b = Burrows(at: at(0), score: score), busiest = 0, bunnies = 0, t = 0.0, free = 0.0
        while b.lives > 0, b.score < 400, t < limit {
            for case .pop(_, .bunny, _) in b.tick(at(t)) { bunnies += 1 }
            busiest = max(busiest, b.up.count)
            if t >= free, let next = b.up.filter({ $0.value.who == .hamster && at(t).timeIntervalSince($0.value.since) > 0.3 }).min(by: { $0.value.since < $1.value.since }) {
                _ = b.press(next.key, at(t)); free = t + reach * .random(in: 0.7...1.3)
            }
            t += 0.01
        }
        return (b, busiest, bunnies)
    }
    private func typical(reach: Double) -> Int { (0..<15).map { _ in play(reach: reach).game.score }.sorted()[7] }

    func testItGetsHarderAllTheWay() {
        for (a, b) in zip(stride(from: 0, to: 200, by: 10), stride(from: 10, through: 200, by: 10)) {
            XCTAssertGreaterThan(Burrows.gap(a), Burrows.gap(b)); XCTAssertGreaterThan(Burrows.stay(a), Burrows.stay(b))
            XCTAssertLessThanOrEqual(Burrows.crowd(a), Burrows.crowd(b)); XCTAssertLessThanOrEqual(Burrows.bunnies(a), Burrows.bunnies(b))
        }
        let slow = typical(reach: 0.6), middling = typical(reach: 0.42), quick = typical(reach: 0.3)
        print("typical scores: slow \(slow), middling \(middling), quick \(quick)")
        XCTAssertGreaterThan(slow, 20); XCTAssertLessThan(slow, middling); XCTAssertLessThan(middling, quick); XCTAssertLessThan(quick, 230)
    }

    func testBunnies() {
        XCTAssertEqual(Burrows.bunnies(7), 0)
        let long = play(reach: 0.2, for: 60)
        XCTAssertGreaterThan(long.bunnies, 0); XCTAssertEqual(long.game.lives, 3, "a bunny leaving by herself costs nothing")
        var b = Burrows(at: at(0), score: 100), t = 0.0
        while !b.up.values.contains(where: { $0.who == .bunny }), t < 60 {
            _ = b.tick(at(t)); t += 0.02
            for (k, v) in b.up where v.who == .hamster { _ = b.press(k, at(t)) }
        }
        let k = b.up.first { $0.value.who == .bunny }!.key, score = b.score, lives = b.lives
        XCTAssertEqual(b.press(k, at(t)), .bunny); XCTAssertEqual(b.lives, lives - 1); XCTAssertEqual(b.score, score)
        XCTAssertEqual(b.press(k, at(t + 0.1)), .ignored, "one slip, one life")
    }

    func testDisguisesOnlyPast100() {
        for (start, expected) in [(100, false), (101, true)] {
            var b = Burrows(at: at(0), score: start), seen = false, t = 0.0
            while t < 200 { // nobody's hit, so nobody scores. Escapes would end it, so begin again
                if b.lives == 0 { b = Burrows(at: at(t), score: start) }
                for case let .pop(k, .disguised, _) in b.tick(at(t)) {
                    if !seen, b.lives > 0 { let lives = b.lives; XCTAssertEqual(b.press(k, at(t + 0.01)), .bunny); XCTAssertEqual(b.lives, lives - 1) }
                    seen = true
                }
                t += 0.02
            }
            XCTAssertEqual(seen, expected)
        }
    }

    func testTheClockStartsWhenHeAppears() throws {
        var b = Burrows(at: at(0))
        _ = b.tick(at(0))
        let k = try XCTUnwrap(b.up.keys.first), until = b.up[k]!.until
        b.appeared(k, at(0.04))
        XCTAssertEqual(b.up[k]!.until.timeIntervalSince(until), 0.04, accuracy: 0.0001)
        guard case .hit(let s) = b.press(k, at(0.54)) else { return XCTFail("should have been a hit") }
        XCTAssertEqual(s, 0.5, accuracy: 0.0001)
    }

    func testLeftAloneTheyGetAwayAndItEnds() {
        var b = Burrows(at: at(0)), away = 0, t = 0.0
        while t < 20 { for e in b.tick(at(t)) { if case .gotAway = e { away += 1 } }; t += 0.02 }
        XCTAssertEqual(away, 3); XCTAssertEqual(b.lives, 0); XCTAssertEqual(b.press(1, at(t)), .ignored)
    }

    func testBestOnlyGoesUp() {
        let best = Best(file: FileManager.default.temporaryDirectory.appendingPathComponent("best-\(UUID().uuidString)/score"))
        defer { try? FileManager.default.removeItem(at: best.file.deletingLastPathComponent()) }
        XCTAssertEqual(best.score, 0); XCTAssertFalse(best.save(0))
        XCTAssertTrue(best.save(12)); XCTAssertFalse(best.save(12)); XCTAssertFalse(best.save(3)); XCTAssertEqual(best.score, 12)
        best.reset(); XCTAssertEqual(best.score, 0); XCTAssertTrue(best.save(5))
    }

    /// Possum mode changes who's drawn and nothing about the rules. The bunny stays a bunny, as she's on our side either way.
    func testPossumsTurnUpAndTheBunnyStays() throws {
        func ink(_ f: Film?) throws -> Data { try XCTUnwrap(try XCTUnwrap(f).stills(1).first?.dataProvider?.data) as Data }
        XCTAssertNotEqual(try ink(Hamster.visit(1, as: .possum)), try ink(Hamster.visit(1)))
        XCTAssertNotEqual(try ink(Hamster.visit(1, .disguised, as: .possum)), try ink(Hamster.visit(1, .disguised)), "her onesie matches the locals")
        XCTAssertEqual(try ink(Hamster.visit(1, .bunny, as: .possum)), try ink(Hamster.visit(1, .bunny)))
        XCTAssertTrue(Look(.dark, .possum).patches.allSatisfy { $0.ground.tank }, "possums come out of the water tank")
        XCTAssertFalse(Look(.dark).patches.contains { $0.ground.tank })
        XCTAssertEqual(Critter.hamster.other, .possum); XCTAssertEqual(Critter.possum.other, .hamster)
    }

    func testPresses() throws {
        var b = Burrows(at: at(0))
        _ = b.tick(at(0))
        let k = try XCTUnwrap(b.up.keys.first), other = k == 1 ? 2 : 1
        XCTAssertEqual(b.press(other, at(0.1)), .miss); XCTAssertEqual(b.press(other, at(0.2)), .ignored, "one slip, one life")
        XCTAssertEqual(b.lives, 2)
        guard case .hit = b.press(k, at(0.3)) else { return XCTFail("should have been a hit") }
        XCTAssertEqual(b.press(k, at(0.4)), .ignored, "no scoring twice off one hamster"); XCTAssertEqual(b.score, 1)
    }
}
