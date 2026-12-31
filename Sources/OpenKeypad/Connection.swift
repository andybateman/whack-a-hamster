import Foundation
import IOKit.hid

enum KeypadError: Error, CustomStringConvertible {
    case open(IOReturn), send(IOReturn), noAnswer, device(UInt8), missing(String), image(String)
    var description: String {
        switch self {
        case .open(let r) where r == kIOReturnExclusiveAccess: return "another program has claimed the keypad"
        case .open(let r) where r == kIOReturnNotPermitted: return "macOS refused access: allow this program under Privacy & Security, Input Monitoring"
        case .open(let r): return "could not open the keypad (\(hex(r)))"
        case .send(let r): return "could not send to the keypad (\(hex(r)))"
        case .noAnswer: return "the keypad did not answer"
        case .device(let c): return "the keypad refused a request (0x\(String(c, radix: 16)))"
        case .missing(let s): return "this keypad has no \(s)"
        case .image(let s): return s
        }
    }
    private func hex(_ r: IOReturn) -> String { "0x" + String(UInt32(bitPattern: r), radix: 16) }
}

/// Where macOS sends one keypad's reports. There's no reliable way to unsubscribe, so this signs up once each time the keypad's plugged in,
/// is never freed and passes the reports to whichever connection is current. After that the keypad's moved on and left no forwarding address.
final class Post {
    fileprivate weak var connection: Connection?
    private let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 4096)
    private var signedUp = false

    /// Main thread only.
    fileprivate func signUp(_ device: IOHIDDevice) {
        guard !signedUp else { return }
        signedUp = true
        IOHIDDeviceRegisterInputReportWithTimeStampCallback(device, buffer, 4096, { context, _, _, _, _, bytes, count, ticks in
            guard let c = Unmanaged<Post>.fromOpaque(context!).takeUnretainedValue().connection else { return }
            c.arrived = Connection.seconds(ticks)
            c.received(Array(UnsafeBufferPointer(start: bytes, count: count)))
        }, Unmanaged.passRetained(self).toOpaque())
    }
}

/// One open keypad. Opened and closed on the main thread, where reports arrive. Requests go out one at a time from another queue,
/// because the panel drops anything that arrives while it's busy. It needs its personal space bar.
final class Connection {
    let device: IOHIDDevice
    private(set) var features = Features()
    var onMessage: ((Message) -> Void)?
    /// When the latest report reached the Mac, in seconds since it started. Main thread only.
    fileprivate(set) var arrived = 0.0
    private let lock = NSLock()
    private let post: Post
    private var waiting: (feature: UInt8, function: UInt8, payload: [UInt8], error: UInt8?, done: DispatchSemaphore)?

    init(device: IOHIDDevice, post: Post, exclusive: Bool) throws {
        self.device = device; self.post = post
        let r = IOHIDDeviceOpen(device, IOOptionBits(exclusive ? kIOHIDOptionsTypeSeizeDevice : kIOHIDOptionsTypeNone))
        guard r == kIOReturnSuccess else { throw KeypadError.open(r) }
        post.connection = self
        post.signUp(device)
        // Common modes. Otherwise an open menu or a dragged window would hold up the panel's answers until we thought it had gone
        IOHIDDeviceScheduleWithRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
    }

    /// Main thread only.
    func close() {
        onMessage = nil
        if post.connection === self { post.connection = nil }
        IOHIDDeviceUnscheduleFromRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
    }

    /// The Mac counts in ticks and their length depends on the processor. What makes it tick is Apple's business.
    fileprivate static func seconds(_ ticks: UInt64) -> Double {
        var base = mach_timebase_info_data_t()
        mach_timebase_info(&base)
        return Double(ticks) * Double(base.numer) / Double(base.denom) / 1e9
    }

    fileprivate func received(_ b: [UInt8]) {
        lock.lock()
        let message = Wire.parse(b, features)
        switch message {
        case let .answer(feature, function, payload, last):
            if waiting?.feature == feature, waiting?.function == function {
                waiting!.payload += payload
                if last { waiting!.done.signal() }
            }
        case let .failure(feature, function, code):
            if waiting?.feature == feature, waiting?.function == function { waiting!.error = code; waiting!.done.signal() }
        default: break
        }
        lock.unlock()
        if let message { onMessage?(message) }
    }

    @discardableResult
    func request(_ bytes: [UInt8], timeout: Double = 0.5) throws -> [UInt8] {
        let done = DispatchSemaphore(value: 0)
        lock.lock(); waiting = (bytes[2], bytes[3] >> 4, [], nil, done); lock.unlock()
        defer { lock.lock(); waiting = nil; lock.unlock() }
        let r = IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, CFIndex(bytes[0]), bytes, bytes.count)
        guard r == kIOReturnSuccess else { throw KeypadError.send(r) }
        guard done.wait(timeout: .now() + timeout) == .success else { throw KeypadError.noAnswer }
        lock.lock(); defer { lock.unlock() }
        if let e = waiting!.error { throw KeypadError.device(e) }
        return waiting!.payload
    }

    func findFeatures() throws {
        func index(_ id: Int, _ name: String, display: Bool = false) throws -> UInt8 {
            let answer = try request(display ? Wire.display(0, 0, Wire.be(id)) : Wire.hidpp(0, 0, Wire.be(id)))
            // The display set echoes the id before the index (yes, there's an echo in here)
            let i = display ? (answer.count > 2 ? answer[2] : 0) : answer[0]
            guard i != 0 else { throw KeypadError.missing(name) }
            return i
        }
        let found = Features(keepAlive: try index(0x0008, "keep-alive"), controls: try index(0x1b04, "page buttons"),
                             brightness: try index(0x8040, "brightness control"), display: try index(0x19a1, "display", display: true))
        lock.lock(); features = found; lock.unlock()
    }

    func layout() throws -> Layout {
        guard let l = Wire.layout(try request(Wire.display(features.display, 1, [1]))) else { throw KeypadError.missing("readable key layout") }
        return l
    }

    func firmware() throws -> String {
        let index = try request(Wire.hidpp(0, 0, [0, 3]))[0]
        for i in 0..<(try request(Wire.hidpp(index, 0))[0]) {
            let p = try request(Wire.hidpp(index, 1, [i]))
            if p[0] & 0x0f == 0 { return String(format: "%02x.%02x.%02x%02x", p[4], p[5], p[6], p[7]) }
        }
        return "unknown"
    }

    /// Sends one JPEG and waits if the panel is busy. `idle` runs between tries to keep the panel ours.
    func draw(_ jpeg: [UInt8], at r: Rect, idle: () throws -> Void) throws {
        let packets = Wire.image(features.display, jpeg: jpeg, at: r)
        let giveUp = Date().addingTimeInterval(2)
        retry: while true {
            for p in packets {
                switch try request(p).first {
                case Wire.accepted: continue
                case Wire.busy where Date() < giveUp: usleep(3000); try idle(); continue retry
                case let status: throw KeypadError.device(status ?? 0xff)
                }
            }
            return
        }
    }
}
