import ImageIO
import XCTest
@testable import OpenKeypad

/// Byte strings marked "recorded" came off my keypad on 28th December 2026.
final class WireTests: XCTestCase {
    let f = Features(keepAlive: 4, controls: 0x0b, brightness: 0x0f, display: 2)
    func bytes(_ s: String, _ n: Int = 0) -> [UInt8] {
        let b = s.split(separator: " ").map { UInt8($0, radix: 16)! }
        return b + [UInt8](repeating: 0, count: max(0, n - b.count))
    }

    func testKeyReports() {
        XCTAssertEqual(Wire.parse(bytes("13 ff 02 00 c3 01 01", 32), f), .keys([1]))       // recorded
        XCTAssertEqual(Wire.parse(bytes("13 ff 02 00 c6 01 09 07", 32), f), .keys([7, 9])) // recorded, two held
        XCTAssertEqual(Wire.parse(bytes("13 ff 02 00 c8 01 00", 32), f), .keys([]))        // recorded, let go
    }

    func testPageButtons() {
        XCTAssertEqual(Wire.parse(bytes("11 ff 0b 00 01 a1", 20), f), .pageButtons([Wire.pageLeft])) // recorded
        XCTAssertEqual(Wire.parse(bytes("11 ff 0b 00 01 a1 01 a2", 20), f), .pageButtons([Wire.pageLeft, Wire.pageRight]))
        XCTAssertEqual(Wire.parse(bytes("11 ff 0b 00", 20), f), .pageButtons([]))                    // recorded
    }

    func testOtherProgramsAreIgnored() {
        XCTAssertNil(Wire.parse(bytes("13 ff 02 2e c0 00 01", 32), f)) // recorded, Logitech's drawing
        XCTAssertNil(Wire.parse(bytes("11 ff 04 1e 0b b8", 20), f))    // recorded, Logitech's keep-alive
        XCTAssertNil(Wire.parse(bytes("11 ff ff 04 1e 05", 20), f))
        XCTAssertNil(Wire.parse([0x13, 0xff], f))
        XCTAssertNil(Wire.parse([], f))
    }

    func testAnswersAndScreen() {
        XCTAssertEqual(Wire.parse(bytes("13 ff 02 10 c1 a1", 32), f), .screen(host: false))
        XCTAssertEqual(Wire.parse(bytes("11 ff ff 04 1a 05", 20), f), .failure(feature: 4, function: 1, code: 5))
        guard case let .answer(feature, function, payload, last)? = Wire.parse(bytes("13 ff 02 1a 81 01 00 60", 32), f) else { return XCTFail("should have been taken as a different message") }
        XCTAssertEqual([feature, function], [2, 1]); XCTAssertEqual(payload.prefix(3), [1, 0, 0x60]); XCTAssertFalse(last)
    }

    func testRequests() {
        XCTAssertEqual(Wire.keepAlive(4, milliseconds: 3000), bytes("11 ff 04 1a 0b b8", 20))
        XCTAssertEqual(Wire.divert(0x0b, control: 0x01a2), bytes("11 ff 0b 3a 01 a2 03", 20))
        XCTAssertEqual(Wire.brightness(0x0f, percent: 70), bytes("11 ff 0f 2a 00 46", 20))
    }

    func testTakeScreen() { XCTAssertEqual(Wire.takeScreen(2), bytes("13 ff 02 4a e1 a0", 32)) }

    func testBrightnessIsNeverZero() {
        for p in [0, -5] { XCTAssertEqual(Wire.brightness(0x0f, percent: p)[4...5], [0, 1]) }
        XCTAssertEqual(Wire.brightness(0x0f, percent: 900)[4...5], [0, 100])
    }

    func testLayout() {
        let raw = bytes("01 00 60 01 e0 01 e0 09 00 01 00 18 00 06 00 76 00 76 01 00 b5 00 06 00 76 00 76 01 01 54 00 06 00 76 00 76 "
            + "01 00 18 00 a4 00 76 00 76 01 00 b5 00 a4 00 76 00 76 01 01 53 00 a4 00 76 00 76 01 00 17 01 42 00 76 00 76 "
            + "01 00 b5 01 42 00 76 00 76 01 01 53 01 41 00 76 00 76", 108) // recorded
        let l = Wire.layout(raw)
        XCTAssertEqual(l?.width, 480); XCTAssertEqual(l?.keys.count, 9)
        XCTAssertEqual(l?.keys[2], Rect(x: 340, y: 6, width: 118, height: 118))
        XCTAssertEqual(l?.keys[8], Rect(x: 339, y: 321, width: 118, height: 118))
        XCTAssertNil(Wire.layout(Array(raw.prefix(50))))
        var outside = raw; outside[10] = 0x02 // key 1 now starts at x 536, off the edge of the world
        XCTAssertNil(Wire.layout(outside))
        XCTAssertNil(Wire.layout([UInt8](repeating: 0xff, count: 3000)))
    }

    func testImagePackets() {
        for size in [1, 4075, 4076, 8165, 8166, 65_535] {
            let jpeg = (0..<size).map { UInt8($0 % 251) }
            let packets = Wire.image(2, jpeg: jpeg, at: Rect(x: 339, y: 6, width: 118, height: 118))
            XCTAssertTrue(packets.allSatisfy { $0.count == 4095 })
            XCTAssertEqual(packets[0][5..<20], bytes("01 00 01 00 01 53 00 06 00 76 00 76 00")[...] + Wire.be(size))
            var joined = Array(packets[0][20...])
            for p in packets.dropFirst() { joined += p[5...] }
            XCTAssertEqual(Array(joined.prefix(size)), jpeg)
            for (i, p) in packets.enumerated() {
                XCTAssertEqual(p[4] & 0x80 != 0, i == 0); XCTAssertEqual(p[4] & 0x40 != 0, i == packets.count - 1); XCTAssertEqual(p[4] & 0x20, 0x20)
            }
        }
    }
}

final class FilmTests: XCTestCase {
    func testFilmsKeepTime() throws {
        let cards = ["#f00", "#0f0", "#00f"].map { Picture.key(Face(colour: $0)) }
        XCTAssertEqual([0, 0.4, 0.6, 1.4, 1.6].map(try XCTUnwrap(Film(cards, every: 0.5)).frame), [0, 0, 1, 2, 0])
        XCTAssertEqual([0, 0.6, 1.4, 1.6, 99].map(try XCTUnwrap(Film(cards, every: 0.5, loops: false)).frame), [0, 1, 2, 2, 2])
    }
}

final class RestTests: XCTestCase {
    func testLevels() {
        let r = Rest(dimAfter: 180, blankAfter: 600)
        XCTAssertEqual([0, 179, 180, 599, 600].map { r.level(idle: $0) }, [.awake, .awake, .dim, .dim, .blank])
        XCTAssertEqual(Rest(dimAfter: 0, blankAfter: 0).level(idle: 1e9), .awake)
        XCTAssertEqual(Rest(dimAfter: 0, blankAfter: 60).level(idle: 59), .awake)
    }

    private let start = Date(timeIntervalSince1970: 0), usual = Rest(dimAfter: 180, blankAfter: 600)
    private func at(_ s: Double) -> Date { start.addingTimeInterval(s) }

    func testDarkWhileTheMacsScreenIsOffUntilAPress() {
        var i = Idle(at: start)
        XCTAssertEqual(i.level(at: at(1), screenOff: false, holding: false, rest: usual), .awake)
        XCTAssertEqual(i.level(at: at(2), screenOff: true, holding: false, rest: usual), .blank)
        i.pressed(at: at(5))
        XCTAssertEqual(i.level(at: at(5), screenOff: true, holding: false, rest: usual), .awake)
        XCTAssertEqual(i.level(at: at(605), screenOff: true, holding: false, rest: usual), .blank)
    }

    func testBackgroundWakeStaysDarkAndARealWakeLights() {
        var i = Idle(at: start)
        i.pressed(at: at(10))
        i.restarted(at: at(20), screenOff: true)
        XCTAssertEqual(i.level(at: at(20), screenOff: true, holding: false, rest: usual), .blank)
        XCTAssertEqual(i.level(at: at(30_000), screenOff: false, holding: false, rest: usual), .awake, "a night asleep isn't a night without a press")
        var j = Idle(at: start)
        j.restarted(at: at(30_000), screenOff: false)
        XCTAssertEqual(j.level(at: at(30_001), screenOff: false, holding: false, rest: usual), .awake)
    }

    func testHoldingAButtonKeepsItAwake() {
        var i = Idle(at: start)
        XCTAssertEqual(i.level(at: at(900), screenOff: false, holding: true, rest: usual), .awake)
        XCTAssertEqual(i.level(at: at(1000), screenOff: false, holding: false, rest: usual), .awake)
        XCTAssertEqual(i.level(at: at(1080), screenOff: false, holding: false, rest: usual), .dim)
    }

    func testLeftoverDimmingIsNotNormal() { XCTAssertEqual([15, 14, 70].map(Rest.normal), [70, 14, 70]) }

    func testDimmingNeverBrightens() {
        XCTAssertEqual(Rest.brightness(.dim, normal: 70), 15); XCTAssertEqual(Rest.brightness(.blank, normal: 5), 5)
        XCTAssertEqual(Rest.brightness(.awake, normal: 70), 70)
    }

    func testWakingPressIsLeftOutAndTheNextIsNot() {
        var p = Presses()
        var c = p.update(held: ["1"], in: [], blank: true)
        XCTAssertTrue(c.pressed); XCTAssertEqual(c.down, [])
        c = p.update(held: ["1", "2"], in: ["1"], blank: false)
        XCTAssertEqual(c.down, ["2"])
        c = p.update(held: [], in: p.held, blank: false)
        XCTAssertEqual(c.up, ["2"]); XCTAssertFalse(c.pressed)
        c = p.update(held: ["1"], in: [], blank: false)
        XCTAssertEqual(c.down, ["1"])
        XCTAssertEqual(p.update(held: [], in: ["1"], blank: false).up, ["1"])
    }
}

final class PictureTests: XCTestCase {
    func testBadColourAndPictureAreReportedNotFatal() {
        var problems: [String] = []
        let i = Picture.key(Face(text: "Hi", colour: "blurple", image: "/nowhere.png")) { problems.append($0) }
        XCTAssertEqual(i.width, 118); XCTAssertEqual(problems.count, 2)
    }

    func testColours() {
        XCTAssertEqual(Picture.parse(colour: "#fff"), Picture.parse(colour: "ffffff"))
        XCTAssertNil(Picture.parse(colour: "#12")); XCTAssertNil(Picture.parse(colour: "+12345"))
    }

    /// Key 1 is top left. Get the flip wrong and it lands bottom left.
    func testPanelPutsTheTopKeyAtTheTop() throws {
        let l = Layout(width: 40, height: 40, keys: [Rect(x: 0, y: 0, width: 10, height: 10), Rect(x: 0, y: 30, width: 10, height: 10)])
        let i = Picture.panel(l, [1: Picture.key(Face(colour: "#fff"), size: 10)])
        let p = try XCTUnwrap(i.dataProvider?.data as Data?)
        XCTAssertGreaterThan(p[5 * i.bytesPerRow + 5 * 4], 200); XCTAssertLessThan(p[35 * i.bytesPerRow + 5 * 4], 50)
    }

    /// Noise is the hardest picture to compress. Sound logic.
    func testNoisyPanelFits() throws {
        let i = Picture.canvas(480, 480) { c in
            var g = SystemRandomNumberGenerator()
            for n in 0..<(480 * 480) { c.data!.storeBytes(of: g.next(), toByteOffset: n * 4, as: UInt32.self) }
        }
        XCTAssertLessThanOrEqual(try Picture.jpeg(i).count, Wire.maxImageBytes)
    }

    /// The panel accepts JPEGs with odd sampling but shows garbage. These two layouts have been seen to work on mine.
    func testJpegUsesSamplingThePanelCanShow() throws {
        let b = try Picture.jpeg(Picture.key(Face(text: "Hi", colour: "#26d")))
        var i = 2
        while b[i + 1] != 0xc0 { i += 2 + (Int(b[i + 2]) << 8 | Int(b[i + 3])); if i + 20 > b.count { return XCTFail("not a baseline JPEG") } }
        XCTAssertTrue([[0x11, 0x11, 0x11], [0x22, 0x11, 0x11]].contains([b[i + 11], b[i + 14], b[i + 17]]))
    }

    func testAFlashIsTwoPulsesThenGone() {
        let f = Flash(colour: CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1), start: 1_000_000_000, seconds: 0.8)
        func at(_ s: Double) -> Double? { f.strength(at: 1_000_000_000 + UInt64(s * 1e9)) }
        XCTAssertEqual(at(0)!, 0.75, accuracy: 0.001); XCTAssertLessThan(at(0.38)!, 0.1)
        XCTAssertGreaterThan(at(0.41)!, 0.6); XCTAssertNil(at(0.8))
    }
}

final class SavingTests: XCTestCase {
    func testAFilmSaysWhenItsNextFrameIsDue() throws {
        let frames = [0.2, 0.5, 0.8].map { grey in Picture.canvas(8, 8) { $0.setFillColor(CGColor(gray: grey, alpha: 1)); $0.fill(CGRect(x: 0, y: 0, width: 8, height: 8)) } }
        let once = try XCTUnwrap(Film(frames, every: 0.1, loops: false)), loop = try XCTUnwrap(Film(frames, every: 0.1))
        XCTAssertEqual(try XCTUnwrap(once.wait(at: 0.03)), 0.07, accuracy: 0.0001)
        XCTAssertNil(once.wait(at: 0.31), "finished, so nothing to wake up for")
        XCTAssertEqual(try XCTUnwrap(loop.wait(at: 0.32)), 0.08, accuracy: 0.0001)
    }

    func testItCalmsDownWhenLeftAlone() {
        let start = Date(timeIntervalSince1970: 1000), rest = Rest()
        var idle = Idle(at: start)
        XCTAssertFalse(idle.calm(at: start.addingTimeInterval(29), rest: rest)); XCTAssertTrue(idle.calm(at: start.addingTimeInterval(30), rest: rest))
        idle.pressed(at: start.addingTimeInterval(40))
        XCTAssertFalse(idle.calm(at: start.addingTimeInterval(41), rest: rest))
    }
}
