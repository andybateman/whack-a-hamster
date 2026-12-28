import Foundation

/// The bytes that go to and from the keypad. No device access here so all of it can be tested. See PROTOCOL.md for the byte-by-byte.
public struct Rect: Equatable, Sendable {
    public var x, y, width, height: Int
    public init(x: Int, y: Int, width: Int, height: Int) { self.x = x; self.y = y; self.width = width; self.height = height }
}

public struct Layout: Equatable, Sendable {
    public var width, height: Int
    /// Keys 1 to 9, in the order the device lists them.
    public var keys: [Rect]
}

/// Where the firmware put each feature. Looked up on connecting because an update could move them. Ask for directions, don't guess.
struct Features: Equatable {
    var keepAlive: UInt8 = 0, controls: UInt8 = 0, brightness: UInt8 = 0, display: UInt8 = 0
}

enum Message: Equatable {
    case keys(Set<Int>)
    case pageButtons(Set<Int>)
    /// false when the panel has gone back to the logo
    case screen(host: Bool)
    case answer(feature: UInt8, function: UInt8, payload: [UInt8], last: Bool)
    case failure(feature: UInt8, function: UInt8, code: UInt8)
}

enum Wire {
    static let vendor = 0x046d, product = 0xc354
    /// Marks our requests so we don't open anyone else's mail.
    static let softwareID: UInt8 = 0x0a
    static let pageLeft = 0x01a1, pageRight = 0x01a2
    static let imagePacketSize = 4095, maxImageBytes = 0xffff
    static let accepted: UInt8 = 0, busy: UInt8 = 0xfb

    static func hidpp(_ feature: UInt8, _ function: UInt8, _ params: [UInt8] = []) -> [UInt8] {
        pad([0x11, 0xff, feature, function << 4 | softwareID] + params, to: 20)
    }

    static func display(_ feature: UInt8, _ function: UInt8, _ params: [UInt8] = []) -> [UInt8] {
        pad([0x13, 0xff, feature, function << 4 | softwareID, 0xe1] + params, to: 32)
    }

    static func keepAlive(_ feature: UInt8, milliseconds: Int) -> [UInt8] {
        hidpp(feature, 1, be(min(max(milliseconds, 500), 10_000)))
    }

    /// Takes the screen from the logo, same as Logitech's software does after power-on. Refused (error 2) if we already have it.
    static func takeScreen(_ feature: UInt8) -> [UInt8] { display(feature, 4, [0xa0]) }

    /// Never sends 0. It's reported to reset the device, which is a dim idea.
    static func brightness(_ feature: UInt8, percent: Int) -> [UInt8] {
        hidpp(feature, 2, be(min(max(percent, 1), 100)))
    }

    static func divert(_ feature: UInt8, control: Int) -> [UInt8] {
        hidpp(feature, 3, be(control) + [0x03])
    }

    static func image(_ feature: UInt8, jpeg: [UInt8], at r: Rect) -> [[UInt8]] {
        precondition(!jpeg.isEmpty && jpeg.count <= maxImageBytes)
        var packets: [[UInt8]] = [], offset = 0
        while offset < jpeg.count {
            let part = packets.count + 1
            var p: [UInt8] = [0x14, 0xff, feature, 2 << 4 | softwareID, 0]
            if part == 1 { p += [1, 0, 1, 0] + be(r.x) + be(r.y) + be(r.width) + be(r.height) + [0] + be(jpeg.count) }
            let end = min(jpeg.count, offset + imagePacketSize - p.count)
            // The part number only has four bits. We never need more than 17 parts, so it wraps once at most (that's a wrap)
            p[4] = UInt8(part & 0x0f) | 0x20 | (part == 1 ? 0x80 : 0) | (end == jpeg.count ? 0x40 : 0)
            p += jpeg[offset..<end]
            offset = end
            packets.append(pad(p, to: imagePacketSize))
        }
        return packets
    }

    /// `b` starts with the report id, the way macOS delivers it.
    static func parse(_ b: [UInt8], _ f: Features) -> Message? {
        guard b.count >= 6, b[0] == 0x11 || b[0] == 0x13, b[1] == 0xff else { return nil }
        let isDisplay = b[0] == 0x13
        if b[2] == 0xff { return b[4] & 0x0f == softwareID ? .failure(feature: b[3], function: b[4] >> 4, code: b[5]) : nil }
        if b[3] & 0x0f == softwareID {
            return .answer(feature: b[2], function: b[3] >> 4, payload: Array(b[(isDisplay ? 5 : 4)...]), last: !isDisplay || b[4] & 0x40 != 0)
        }
        if isDisplay, f.display != 0, b[2] == f.display {
            if b[3] == 0x00, b[5] == 1 { return .keys(Set(b[6...].prefix { $0 != 0 }.map(Int.init))) }
            if b[3] == 0x10 { return .screen(host: b[5] == 0xa0) }
        }
        if !isDisplay, f.controls != 0, b[2] == f.controls, b[3] == 0x00 {
            var held = Set<Int>()
            for i in stride(from: 4, to: b.count - 1, by: 2) {
                let id = Int(b[i]) << 8 | Int(b[i + 1])
                if id == 0 { break }
                held.insert(id)
            }
            return .pageButtons(held)
        }
        return nil
    }

    /// The answer to display function 1: display, size, panel, key count, then 9 bytes a key.
    static func layout(_ p: [UInt8]) -> Layout? {
        func u(_ i: Int) -> Int { Int(p[i]) << 8 | Int(p[i + 1]) }
        guard p.count >= 9, p[7] > 0, p.count >= 9 + Int(p[7]) * 9 else { return nil }
        let l = Layout(width: u(3), height: u(5), keys: (0..<Int(p[7])).map {
            let o = 9 + $0 * 9
            return Rect(x: u(o + 1), y: u(o + 3), width: u(o + 5), height: u(o + 7))
        })
        let sane = l.width > 0 && l.width <= 4096 && l.height > 0 && l.height <= 4096
            && l.keys.allSatisfy { $0.width > 0 && $0.height > 0 && $0.x + $0.width <= l.width && $0.y + $0.height <= l.height }
        return sane ? l : nil
    }

    static func be(_ v: Int) -> [UInt8] { [UInt8(v >> 8 & 0xff), UInt8(v & 0xff)] }
    private static func pad(_ b: [UInt8], to n: Int) -> [UInt8] { b + [UInt8](repeating: 0, count: n - b.count) }
}
