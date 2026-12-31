import Foundation
import IOKit.hid
import CoreGraphics

/// Claims the keypad, keeps pictures on it and reports presses. If it's unplugged, asleep or in a mood, it reconnects (no strings attached, just the USB lead).
/// Needs the main run loop. Handlers are called on the main thread.
public final class Keypad {
    public enum Event: Equatable, Sendable {
        case connected(firmware: String, layout: Layout)
        case disconnected
        case down(String), up(String)
        /// Something's stopping us. It tries again every 2 seconds, so there's no need to do anything but tell someone.
        case trouble(Trouble)
    }
    public enum Trouble: Equatable, Sendable { case claimed, notAllowed, other(String) }
    public var onEvent: ((Event) -> Void)?
    public var onLog: ((String) -> Void)?
    /// A new film's first picture has been accepted by the panel: which key and when. Called on the main thread.
    /// Times are in seconds since the Mac started, the same clock as `pressedAt`.
    public var onStart: ((Int, Double) -> Void)?
    /// When the latest press or release reached the Mac, however long we took to notice. Read it inside `onEvent`.
    public var pressedAt: Double { connection?.arrived ?? 0 }
    /// Main thread only.
    public var rest = Rest() { didSet { checkRest() } }

    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    private let work = DispatchQueue(label: "openkeypad.device")
    // Main thread only
    private var attached: IOHIDDevice?, post = Post(), connection: Connection?, presses = Presses(), announced = false, lastComplaint = "", retrying = false, closing = 0
    private var idle = Idle(at: Date()), level = Rest.Level.awake, settled = false, restTimer: Timer?, noNap: NSObjectProtocol?
    // Work queue only
    private var live: Connection?, layout: Layout?, timer: DispatchSourceTimer?, lastFeed = Date.distantPast, misses = 0, stumbles = 0
    private var faces: [Int: CGImage] = [:], brightness: Int?, found: Int?, shown = Rest.Level.awake
    private var films: [Int: Film] = [:], filmTimer: DispatchSourceTimer?, onScreen: [Int: Int] = [:], started: [Int: UInt64] = [:], fresh = Set<Int>()
    /// When each key last went by itself and how many are still waiting to.
    private var sent: [Int: UInt64] = [:], queue = 0
    private var flash: Flash?, still = false
    /// The last whole panel sent, kept so only what's changed needs drawing. `painted` says what's on each key.
    private enum Painted: Equatable { case nothing, face(ObjectIdentifier), film(UUID, Int) }
    private var composed: CGContext?, painted: [Int: Painted] = [:]

    public init() {}

    public func start() {
        IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: Wire.vendor, kIOHIDProductIDKey: Wire.product] as CFDictionary)
        let me = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { c, _, _, d in Unmanaged<Keypad>.fromOpaque(c!).takeUnretainedValue().plugged(d) }, me)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { c, _, _, d in Unmanaged<Keypad>.fromOpaque(c!).takeUnretainedValue().unplugged(d) }, me)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        let t = DispatchSource.makeTimerSource(queue: work)
        t.schedule(deadline: .now() + 1, repeating: 1, leeway: .milliseconds(200))
        t.setEventHandler { [weak self] in self?.tick() }
        t.resume()
        work.sync { timer = t }
        let rests = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.checkRest() }
        rests.tolerance = 0.3
        RunLoop.main.add(rests, forMode: .common)
        restTimer = rests
    }

    /// Lets go of the keypad. Call on the main thread.
    public func stop() {
        restTimer?.invalidate(); restTimer = nil
        stayAwake(false)
        attached = nil
        let done = DispatchSemaphore(value: 0)
        work.async { [self] in
            timer?.cancel(); timer = nil
            filmTimer?.cancel(); filmTimer = nil
            if let c = live, shown != .awake { shown = .awake; try? setBrightness(c) }
            live = nil
            done.signal()
        }
        // Answers arrive on this thread's run loop, so keep it turning or the last request never hears back. Loose ends need a run loop.
        // Don't wait on a main queue block here: stop() may be running in one, so it'd be queueing behind itself.
        let giveUp = Date().addingTimeInterval(3)
        while done.wait(timeout: .now()) == .timedOut, Date() < giveUp { RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.05)) }
        connection?.close(); connection = nil
    }

    /// Pictures by key number (1 to 9). Brightness is 1 to 100 or nil to leave it alone. Keys left out go black.
    /// Films play on top of their key's picture. A blank panel stays blank: new pictures appear at the next press.
    public func show(_ pictures: [Int: CGImage], films: [Int: Film] = [:], brightness: Int? = nil) {
        work.async { [self] in
            // A key that's lost its film needs its picture back, even if the picture hasn't changed
            let changed = Set(faces.keys).union(pictures.keys).filter { faces[$0] !== pictures[$0] }.union(self.films.keys.filter { films[$0] == nil })
            let now = DispatchTime.now().uptimeNanoseconds
            for (k, f) in films where self.films[k]?.id != f.id { started[k] = now; onScreen[k] = nil; fresh.insert(k) }
            self.films = films
            faces = pictures
            for (k, p) in painted { if case .face = p { painted[k] = nil } } // a freed picture's address can be used again
            let dim = brightness != self.brightness
            self.brightness = brightness
            guard live != nil, shown != .blank else { return }
            nextFrames(); playOn() // new films go first, as somebody may be waiting to see their hit land
            attempt { c, _ in
                if dim { try self.setBrightness(c) }
                try self.draw(c, keys: changed)
            }
        }
    }

    /// Tints every key for a moment while the films carry on underneath. Only shows while a film is playing, as that's what redraws the panel.
    public func flash(_ colour: CGColor, seconds: Double = 0.8) {
        work.async { [self] in
            flash = Flash(colour: colour, start: DispatchTime.now().uptimeNanoseconds, seconds: seconds)
            playFilms()
        }
    }

    // MARK: Main thread

    private func plugged(_ d: IOHIDDevice) {
        if let old = attached { // replugged so fast the goodbye hasn't arrived
            if old == d { return }
            unplugged(old)
        }
        attached = d; post = Post()
        idle.restarted(at: Date(), screenOff: macScreenOff)
        checkRest()
        connect()
    }

    private func unplugged(_ d: IOHIDDevice) {
        guard d == attached else { return }
        attached = nil
        onLog?("keypad unplugged")
        lastComplaint = ""
        if connection == nil { onEvent?(.disconnected) } else { announced = true; disconnect() }
    }

    private func connect() {
        guard connection == nil, let d = attached else { return }
        if closing > 0 { return retry() } // let the old one shut the door behind it first
        do {
            let c = try Connection(device: d, post: post, exclusive: true)
            connection = c
            stayAwake(true)
            c.onMessage = { [weak self] in self?.received($0) }
            work.async { [self] in setUp(c) }
        } catch { complain(error); retry() }
    }

    private func retry() {
        guard !retrying else { return }
        retrying = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.retrying = false; self?.connect() }
    }

    private func disconnect() {
        guard let c = connection else { return }
        connection = nil; c.onMessage = nil
        stayAwake(false)
        closing += 1
        // Closed only once the work queue has finished with it. No pulling the rug out
        work.async { [self] in
            if live === c { live = nil }
            DispatchQueue.main.async { [self] in c.close(); closing -= 1 }
        }
        update(held: [], in: presses.held)
        if announced { announced = false; onEvent?(.disconnected) }
    }

    /// Logs a repeating problem once. Nobody likes a broken record.
    private func complain(_ error: Error) {
        let s = "\(error)"
        guard s != lastComplaint else { return }
        lastComplaint = s
        onLog?(s + "; trying again every 2 seconds")
        switch error {
        case KeypadError.open(kIOReturnExclusiveAccess): onEvent?(.trouble(.claimed))
        case KeypadError.open(kIOReturnNotPermitted): onEvent?(.trouble(.notAllowed))
        default: onEvent?(.trouble(.other(s)))
        }
    }

    /// macOS slows timers in background apps and a keep-alive over 3 seconds late loses the screen. You snooze, you lose.
    /// The Mac itself can still sleep and without a keypad so can we.
    private func stayAwake(_ on: Bool) {
        if on, noNap == nil {
            noNap = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Keeping the keypad's screen on")
        } else if !on, let n = noNap { ProcessInfo.processInfo.endActivity(n); noNap = nil }
    }

    private func received(_ m: Message) {
        switch m {
        case .keys(let k): update(held: Set(k.map(String.init)), in: presses.held.filter { Int($0) != nil })
        case .pageButtons(let k):
            var names = Set<String>()
            if k.contains(Wire.pageLeft) { names.insert("left") }
            if k.contains(Wire.pageRight) { names.insert("right") }
            update(held: names, in: presses.held.filter { Int($0) == nil })
        case .screen(host: false): restart("the panel went back to the logo")
        default: break
        }
    }

    /// Each report lists everything held in one group of buttons. What changed is the difference from last time.
    private func update(held now: Set<String>, in before: Set<String>) {
        let change = presses.update(held: now, in: before, blank: level == .blank)
        if change.pressed { wake() }
        for b in change.up { onEvent?(.up(b)) }
        for b in change.down { onEvent?(.down(b)) }
    }

    /// Works out if the panel should be lit before drawing on it. Look before you LCD.
    private func restart(_ why: String) {
        update(held: [], in: presses.held) // a release can get lost in the sleep, so don't hold on to the past
        idle.restarted(at: Date(), screenOff: macScreenOff)
        checkRest()
        work.async { [self] in redraw(why) }
    }

    private var macScreenOff: Bool { CGDisplayIsAsleep(CGMainDisplayID()) != 0 }

    private func wake() { idle.pressed(at: Date()); checkRest() }

    private func checkRest() {
        let now = idle.level(at: Date(), screenOff: macScreenOff, holding: !presses.held.isEmpty, rest: rest)
        let calm = now != .awake || idle.calm(at: Date(), rest: rest)
        if calm != settled {
            settled = calm
            work.async { [self] in still = calm; playFilms() }
        }
        guard now != level else { return }
        let redraw = now == .blank || level == .blank
        level = now
        onLog?(now == .awake ? "panel awake" : now == .dim ? "panel dimmed" : "panel blanked")
        work.async { [self] in
            shown = now
            attempt { c, _ in
                if redraw { try self.draw(c, keys: nil) }
                try self.setBrightness(c)
            }
        }
    }

    // MARK: Work queue

    private func setUp(_ c: Connection) {
        do {
            try c.findFeatures()
            let l = try c.layout(), version = try c.firmware()
            if found == nil { // only once. Twice and we'd take our own dimming for normal
                let b = try c.request(Wire.hidpp(c.features.brightness, 1))
                found = Rest.normal(read: Int(b[0]) << 8 | Int(b[1]))
            }
            live = c; layout = l; misses = 0; stumbles = 0; composed = nil
            try prepare(c)
            drawAgain(c)
            DispatchQueue.main.async { [self] in
                guard connection === c else { return }
                announced = true; lastComplaint = ""
                onEvent?(.connected(firmware: version, layout: l))
            }
        } catch { lost(c, error) }
    }

    /// Just after power-on or a Mac's wake the panel can accept a picture and not show it. It isn't a morning person,
    /// so send everything again once it's had a moment.
    private func drawAgain(_ c: Connection) {
        for delay in [1.5, 4] {
            work.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, self.live === c else { return }
                self.attempt { c, _ in try self.prepare(c) }
            }
        }
    }

    /// Everything the panel forgets when it loses power or its host.
    private func prepare(_ c: Connection) throws {
        try feed(c)
        if try c.request(Wire.display(c.features.display, 5)).first != 0xa0 {
            try c.request(Wire.takeScreen(c.features.display))
            log("took the screen from the logo")
        }
        for id in [Wire.pageLeft, Wire.pageRight] { try c.request(Wire.divert(c.features.controls, control: id)) }
        try setBrightness(c)
        try draw(c, keys: nil)
    }

    private func setBrightness(_ c: Connection) throws {
        try c.request(Wire.brightness(c.features.brightness, percent: Rest.brightness(shown, normal: brightness ?? found ?? 100)))
    }

    private func feed(_ c: Connection) throws {
        try c.request(Wire.keepAlive(c.features.keepAlive, milliseconds: 3000))
        lastFeed = Date()
    }

    private func tick() {
        guard let c = live else { return }
        if Date().timeIntervalSince(lastFeed) > 5 {
            lastFeed = Date()
            DispatchQueue.main.async { [self] in restart("the Mac was asleep") }
            return
        }
        do { try feed(c); misses = 0 } catch {
            misses += 1
            if misses >= 2 { lost(c, error) }
        }
    }

    /// Wakes up only when some key has a new frame due. When every film has finished or nobody's about to watch the ones that loop, there's
    /// nothing to do and it does it properly.
    private func playFilms(after seconds: Double = 0) {
        filmTimer?.cancel(); filmTimer = nil
        guard !films.isEmpty, live != nil else { return }
        let t = DispatchSource.makeTimerSource(queue: work)
        t.schedule(deadline: .now() + seconds, leeway: .milliseconds(1))
        t.setEventHandler { [weak self] in self?.nextFrames(); self?.playOn() }
        t.resume()
        filmTimer = t
    }

    private func playOn() {
        let now = DispatchTime.now().uptimeNanoseconds
        let waits = films.compactMap { k, f in f.loops && still ? nil : f.wait(at: Double(now - min(now, started[k] ?? now)) / 1e9) }
        // The gap between turns leaves the panel free more often, so a hit seldom has to wait for somebody else's wiggle
        let next = queue > 0 ? 0.02 : flash == nil ? waits.min() : 1 / Film.fps
        if let next { playFilms(after: max(0.001, next)) } else { filmTimer = nil }
    }

    /// Room for a film: 1 to 9.
    private func place(_ key: Int, _ l: Layout) -> Rect? { l.keys.indices.contains(key - 1) ? l.keys[key - 1] : nil }

    /// Keys take turns, one small picture each. A film that's just started jumps the queue: that's usually a hit and nobody likes a late punchline.
    /// The big picture of the whole panel can take 90 ms and holds up the next hit, so it's only for a crowd or for when everything has to land at once.
    private func nextFrames() {
        // After a gap the panel may be back on its logo. tick() sorts that out first
        queue = 0
        guard live != nil, shown != .blank, Date().timeIntervalSince(lastFeed) < 2.5 else { return }
        let now = DispatchTime.now().uptimeNanoseconds
        attempt { c, l in
            let playing = films.filter { place($0.key, l) != nil }
            let frames = playing.reduce(into: [Int: Int]()) { out, f in
                out[f.key] = f.value.frame(at: Double(now - min(now, started[f.key] ?? now)) / 1e9)
            }
            let tint = flash?.strength(at: now)
            let due = frames.keys.filter { onScreen[$0] != frames[$0] }
            if flash != nil {
                try drawAll(c, l, frames, tint: tint)
                if tint == nil { flash = nil } // that last one was clean, so no red left behind
                return
            }
            let new = due.filter(fresh.contains)
            guard let k = (new.isEmpty ? due : new).min(by: { sent[$0] ?? 0 < sent[$1] ?? 0 }), let r = place(k, l), let n = frames[k], let film = playing[k] else { return }
            // Holding still, they all go at once. Taking turns, there'd always be one more frame due and nobody would ever sit down
            let alone = due.count == 1 || !still && (new.count == 1 || new.isEmpty && due.count <= 4)
            let feedIfDue = { if Date().timeIntervalSince(self.lastFeed) > 1 { try self.feed(c) } }
            if alone {
                try c.draw(film.frames[n], at: r, idle: feedIfDue)
                onScreen[k] = n; sent[k] = now; queue = due.count - 1
                announce([k])
            } else {
                try drawAll(c, l, frames)
            }
        }
    }

    private func drawAll(_ c: Connection, _ l: Layout, _ frames: [Int: Int], tint: Double? = nil) throws {
        // Only the keys that changed get decoded and drawn. The rest are still there from last time
        let black = CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1), canvas = composed ?? Picture.context(l.width, l.height)
        if composed == nil {
            composed = canvas; painted = [:]
            canvas.setFillColor(black); canvas.fill(CGRect(x: 0, y: 0, width: l.width, height: l.height))
        }
        for (i, r) in l.keys.enumerated() {
            let k = i + 1, film = frames[k].flatMap { n in films[k].map { ($0, n) } }
            let new = film.map { Painted.film($0.0.id, $0.1) } ?? faces[k].map { .face(ObjectIdentifier($0)) } ?? .nothing
            guard painted[k] != new else { continue }
            painted[k] = new
            let box = CGRect(x: r.x, y: l.height - r.y - r.height, width: r.width, height: r.height)
            if let i = film.flatMap({ $0.0.image($0.1) }) ?? faces[k] { canvas.draw(i, in: box) } else { canvas.setFillColor(black); canvas.fill(box) }
        }
        var whole = canvas.makeImage()!
        if let tint, let flash { whole = flash.over(whole, tint) }
        try c.draw(try Picture.jpeg(whole), at: Rect(x: 0, y: 0, width: l.width, height: l.height)) {
            if Date().timeIntervalSince(self.lastFeed) > 1 { try self.feed(c) }
        }
        onScreen = frames
        announce(Set(frames.keys))
    }

    private func announce(_ keys: Set<Int>) {
        let new = fresh.intersection(keys), now = Double(DispatchTime.now().uptimeNanoseconds) / 1e9
        guard !new.isEmpty else { return }
        fresh.subtract(new)
        DispatchQueue.main.async { [weak self] in for k in new { self?.onStart?(k, now) } }
    }

    private func redraw(_ why: String) {
        guard let c = live else { return }
        log("\(why), setting it up again")
        attempt { c, _ in try self.prepare(c) }
        drawAgain(c)
    }

    /// One missed answer gets a second chance: the panel's set up again from scratch. Two in a row and we start over with a new connection.
    private func attempt(_ body: (Connection, Layout) throws -> Void) {
        guard let c = live, let l = layout else { return }
        do { try body(c, l); stumbles = 0 } catch KeypadError.noAnswer where stumbles == 0 {
            stumbles = 1
            work.async { [self] in redraw("the keypad missed a message") }
        } catch { lost(c, error) }
    }

    private func lost(_ c: Connection, _ error: Error) {
        if live === c { live = nil }
        DispatchQueue.main.async { [self] in
            guard connection === c else { return }
            complain(error)
            disconnect()
            retry()
        }
    }

    private func log(_ s: String) { DispatchQueue.main.async { [self] in onLog?(s) } }

    /// nil draws the whole panel. One changed key goes alone. Several go as one picture because the panel takes it faster
    /// (it's quicker to see the big picture).
    private func draw(_ c: Connection, keys: Set<Int>?) throws {
        guard let l = layout else { return }
        let faces = shown == .blank ? [:] : self.faces // paint it black: brightness 0 is reported to reset the panel
        let feedIfDue = { if Date().timeIntervalSince(self.lastFeed) > 1 { try self.feed(c) } }
        if let keys {
            // A film draws its own key. While any are playing, change keys one by one or the big picture would paint over them
            let valid = keys.filter { l.keys.indices.contains($0 - 1) && films[$0] == nil }
            if valid.isEmpty { return }
            if valid.count == 1 || !films.isEmpty { for k in valid {
                let r = l.keys[k - 1]
                try c.draw(try Picture.jpeg(Picture.canvas(r.width, r.height) { ctx in
                    if let i = faces[k] { ctx.draw(i, in: CGRect(x: 0, y: 0, width: r.width, height: r.height)) }
                }), at: r, idle: feedIfDue)
            }; return }
        }
        onScreen = [:] // films start from their still, so have them draw their frame again
        try c.draw(try Picture.jpeg(Picture.panel(l, faces)), at: Rect(x: 0, y: 0, width: l.width, height: l.height), idle: feedIfDue)
        playFilms()
    }
}
