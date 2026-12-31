import CoreGraphics
import Foundation
import IOKit.pwr_mgt
import OpenKeypad

/// Whack-a-mole on the keypad, starring hamsters (the moles were on a break, digging holes). Hit them before they hide.
/// They get faster and turn up in bigger crowds. The bunny is a friend: hit her and it
/// costs a life, as does a miss. Three and you're out.
/// Any picture button starts a game apart from four on the title screen: Light, Random and Dark pick the look and Possums
/// swaps every hamster for a possum and every burrow for a water tank. The page buttons step through the looks too and holding left quits.
/// After that left quits and right goes back a step: from the game to the score, then to the title.
public final class Game {
    /// What to tell the person at the Mac and what to do when they quit from the panel.
    public enum News { case looking, ready(firmware: String), unplugged, trouble(Keypad.Trouble) }
    public var onNews: ((News) -> Void)?, onQuit: (() -> Void)?
    public var best: Int { Best.usual.score }
    public init() {}

    let keypad = Keypad()
    var pictures: [Int: CGImage] = [:], films: [Int: Film] = [:]
    var burrows = Burrows(at: Date()), round = 0, playing = false, waiting = false, reactions: [Double] = [], clock: Timer?, lastHit = -1
    /// True once this game's score is written down, however it ended.
    var recorded = true, newBest = false

    /// Drawn the first time each is picked, as most people settle on one.
    private var looks: [Critter: [Mode: Look]] = [:]
    var mode = Mode.saved, critter = Critter.saved
    var look: Look {
        if let l = looks[critter]?[mode] { return l }
        let l = Look(mode, critter)
        looks[critter, default: [:]][mode] = l
        return l
    }
    /// The title screen is up, where the page buttons choose light or dark.
    var titles = false, holdToQuit: Timer?
    private var active = IOPMAssertionID(0)
    /// The key showing the best score, if any. Hold it to start afresh.
    var bestKey: Int?, holdToReset: Timer?
    /// Which ground each key has now.
    var lie = [Int](repeating: 0, count: 10), began = Date(), ended = Date()
    let artist = DispatchQueue(label: "hamster.artist", qos: .userInteractive, attributes: .concurrent)

    /// Turns the keypad's clock into a date. Both are read now, so it's good to well under a millisecond.
    static func date(_ uptime: Double) -> Date { Date(timeIntervalSinceNow: uptime - Double(DispatchTime.now().uptimeNanoseconds) / 1e9) }

    public func start() {
        keypad.onEvent = { [self] in
            switch $0 {
            case .connected(let firmware, _): onNews?(.ready(firmware: firmware)); welcome()
            case .disconnected: onNews?(.unplugged); forget()
            case .trouble(let t): onNews?(.trouble(t))
            case .down("left") where titles: holdToQuit = Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { [self] _ in quit() }
            case .up("left"): if let hold = holdToQuit { hold.invalidate(); holdToQuit = nil; step(-1) } // on the way up. On the way down, holding to quit would change the look too
            case .down("right") where titles: step(1)
            case .down("left"): quit()
            case .down("right") where waiting: welcome()
            case .down(let b) where waiting && bestKey == Int(b): holdBest()
            case .up(let b) where bestKey == Int(b): letGoOfBest()
            case .down(let b) where titles && Game.modeKeys[b] != nil: choose(Game.modeKeys[b]!)
            case .down(Game.possumKey) where titles: swap()
            case .down where waiting: newGame()
            case .down("right"): if playing { playing = false; ended = Date(); end() } // the score first, so a slip doesn't lose it
            case .down(let b): if let k = Int(b) { press(k) }
            case .up: break
            }
        }
        keypad.onStart = { [self] in if playing { burrows.appeared($0, Game.date($1)) } }
        onNews?(.looking)
        keypad.start()
    }

    /// Unplugged mid-game. The score's safe, the hamsters are on their own.
    private func forget() {
        holdToQuit?.invalidate(); holdToQuit = nil; holdToReset?.invalidate(); holdToReset = nil
        titles = false; bestKey = nil; playing = false; waiting = false
        record(); round += 1
    }

    private func quit() { onQuit?() }

    /// Saves the score and hands the panel back. Call it once, on the way out.
    public func stop() { clock?.invalidate(); record(); keypad.stop() }

    func record() {
        guard !recorded else { return }
        recorded = true
        newBest = Best.usual.save(burrows.score)
    }

    /// A fresh scene: burrows everywhere apart from the cards and films given.
    func set(_ cards: [Int: CGImage] = [:], _ moving: [Int: Film?] = [:]) {
        for k in 1...9 { newGround(k) }
        for (k, card) in cards { pictures[k] = card }
        films = moving.compactMapValues { $0 }
        keypad.show(pictures, films: films)
    }

    /// A change of scenery, never the same patch twice running.
    func newGround(_ k: Int) {
        lie[k] = look.patches.indices.filter { $0 != lie[k] }.randomElement()!
        pictures[k] = look.patches[lie[k]].still
    }

    /// Changes one key and lets the others carry on with what they were doing.
    func play(_ film: Film?, on k: Int) { films[k] = film; keypad.show(pictures, films: films) }

    /// Only runs if nothing else has happened in the game since. Old news gets dropped.
    func after(_ seconds: Double, _ body: @escaping () -> Void) {
        round += 1
        let mine = round
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [self] in if mine == round { body() } }
    }

    func welcome() {
        holdToReset?.invalidate(); holdToReset = nil
        playing = false; waiting = true; titles = true; round += 1
        let best = Best.usual.score
        var cards = [2: look.card("Press\nto play", .blue), 7: look.card("Don't hit\nthe bunny", .pink)]
        for (k, m, name) in [(4, Mode.light, "◀\nLight"), (5, .random, "Random"), (6, .dark, "▶\nDark")] { cards[k] = look.card(name, m == mode ? .gold : .grey) }
        cards[3] = look.card("Possums", critter == .possum ? .gold : .grey)
        bestKey = best > 0 ? 8 : nil
        if best > 0 { cards[8] = look.card("Best\n\(best)", .green) }
        set(cards, [1: look.dancer, 9: look.friend])
    }

    /// Top right on the title screen. Gold means the possums are in and the dancer next door changes to prove it.
    static let possumKey = "3"

    func swap() { critter = critter.other; critter.save(); welcome() }

    /// The title screen's middle row. They look like buttons, so they'd better be buttons.
    static let modeKeys: [String: Mode] = ["4": .light, "5": .random, "6": .dark]

    func step(_ n: Int) {
        let all = Mode.allCases, i = all.firstIndex(of: mode)! + n
        if all.indices.contains(i) { choose(all[i]) }
    }

    func choose(_ m: Mode) {
        guard m != mode else { return }
        mode = m; mode.save(); welcome()
    }

    func holdBest() {
        guard let k = bestKey else { return }
        play(Hamster.fill(look.card("Hold to\nreset", .grey), look.card("Hold to\nreset", .pink), 1.5), on: k)
        holdToReset?.invalidate()
        holdToReset = Timer.scheduledTimer(withTimeInterval: 1.6, repeats: false) { [self] _ in
            Best.usual.reset()
            holdToReset = nil; bestKey = nil
            pictures[k] = look.card("Best\n0", .green)
            play(Hamster.land(look.card("Reset!", .gold)), on: k)
            after(1) { [self] in play(nil, on: k) }
        }
    }

    /// Let go too soon and the score's safe. The hint stays up for a moment so it can be read.
    func letGoOfBest() {
        guard let hold = holdToReset, let k = bestKey else { return }
        hold.invalidate(); holdToReset = nil
        play(Hamster.land(look.card("Hold to\nreset", .grey)), on: k)
        after(0.8) { [self] in play(nil, on: k) }
    }

    func newGame() {
        holdToQuit?.invalidate(); holdToQuit = nil; holdToReset?.invalidate(); holdToReset = nil; bestKey = nil
        waiting = false; titles = false; reactions = []; playing = false
        set()
        count(3)
    }

    func count(_ n: Int) {
        if n == 0 { play(nil, on: 5); burrows = Burrows(at: Date().addingTimeInterval(0.25)); began = Date(); playing = true; recorded = false; startClock(); return }
        play(look.counts[n - 1], on: 5)
        after(0.7) { [self] in count(n - 1) }
    }

    private func startClock() {
        clock?.invalidate()
        let t = Timer(timeInterval: 0.02, repeats: true) { [self] _ in tick() }
        RunLoop.main.add(t, forMode: .common)
        clock = t
    }

    /// The clock only runs during a game.
    func tick() {
        guard playing else { clock?.invalidate(); clock = nil; return }
        for e in burrows.tick(Date()) {
            switch e {
            case let .pop(k, who, stay): pop(k, who, stay)
            case .gotAway(let k): play(look.patches[lie[k]].gotAway, on: k)
            }
        }
        if burrows.lives == 0 { finish() }
    }

    /// Drawn off the main thread, where the presses arrive. If the game's moved on by the time he's ready, he stays home.
    func pop(_ k: Int, _ who: Burrows.Who, _ stay: Double) {
        newGround(k)
        let ground = look.patches[lie[k]].ground, since = burrows.up[k]?.since
        artist.async { [self] in
            let film = Hamster.visit(stay, who, as: critter, on: ground)
            DispatchQueue.main.async { [self] in if playing, burrows.up[k]?.since == since { play(film, on: k) } }
        }
    }

    func press(_ k: Int) {
        guard playing else { return }
        keepScreenOn()
        let patch = look.patches[lie[k]]
        switch burrows.press(k, Game.date(keypad.pressedAt)) {
        case .hit(let seconds): reactions.append(seconds); play(nextHit(patch.hits), on: k)
        case .bunny: play(patch.hurt, on: k); keypad.flash(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
        case .miss: play(patch.wrong, on: k)
        case .ignored: break
        }
        if burrows.lives == 0 { finish() }
    }

    /// macOS doesn't count the keypad's buttons as somebody being there. Without this the Mac's screen goes off mid-game and takes the panel with it.
    private func keepScreenOn() { IOPMAssertionDeclareUserActivity("Whacking hamsters" as CFString, kIOPMUserActiveLocal, &active) }

    /// Any of them but the last one, so no joke gets told twice running.
    func nextHit(_ hits: [Film?]) -> Film? {
        lastHit = hits.indices.filter { $0 != lastHit }.randomElement() ?? 0
        return hits[lastHit]
    }

    /// What the keys show right now, for checking the screens without the panel.
    public func snapshot() -> CGImage {
        Picture.canvas(380, 380) { c in
            for k in 1...9 {
                let at = CGRect(x: (k - 1) % 3 * 130, y: (2 - (k - 1) / 3) * 130, width: 118, height: 118)
                if let i = films[k]?.stills(1).first ?? pictures[k] { c.draw(i, in: at) }
            }
        }
    }

    /// The title and score screens in each look, for the README. No panel needed.
    public func screens() -> [CGImage] {
        critter = .hamster
        return Mode.allCases.flatMap { m -> [CGImage] in
            mode = m
            welcome(); bestKey = nil
            return [snapshot()]
        }
    }

    /// The same busy moment and the title, with the possums in. Nothing is saved, so the camera doesn't change anybody's game.
    public func possums() -> [CGImage] {
        critter = .possum; mode = .random
        let busy = pose(as: .possum)
        welcome(); bestKey = nil
        return [busy, snapshot()]
    }

    /// A busy moment, posed for the camera.
    public func pose(as who: Critter = .hamster) -> CGImage {
        critter = who; mode = .random; set()
        let g = Ground.all.map { $0.withTank(who == .possum) }
        films = [1: Hamster.visit(1.4, as: who, on: g[1])!, 3: Hamster.visit(1.4, .bunny, on: g[4])!, 5: Hamster.hit(.splat, as: who, on: g[2])!, 6: Hamster.visit(1.4, as: who, on: g[3])!,
                 7: Hamster.visit(1.4, .disguised, as: who, on: g[0])!, 8: Hamster.hit(.pow, as: who, on: g[5])!]
        return snapshot()
    }

    /// Lets the last miss sink in before the score goes up.
    func finish() { playing = false; ended = Date(); after(0.8) { [self] in end() } }

    func end() {
        record()
        let score = burrows.score, seconds = Int(ended.timeIntervalSince(began)), time = String(format: "%d:%02d", seconds / 60, seconds % 60)
        let average = reactions.isEmpty ? "none" : "\(Int((reactions.reduce(0, +) / Double(reactions.count) * 1000).rounded())) ms"
        let fastest = reactions.min().map { "\(Int(($0 * 1000).rounded())) ms" } ?? "none"
        let total = look.card("\(score)", .green), record = newBest ? look.card("NEW\nBEST!", .gold) : look.card("Best\n\(Best.usual.score)", .green)
        set([1: look.card("GAME\nOVER", .blue), 3: look.card("Time\n\(time)", .grey), 4: look.card("Score", .grey), 5: total, 6: record,
             7: look.card("Average\n\(average)", .grey), 8: look.card("Fastest\n\(fastest)", .grey), 9: look.card("Press\nto play", .blue)],
            [2: newBest ? look.dancer : look.dizzy, 5: Hamster.land(total), 6: Hamster.land(record)])
        bestKey = Best.usual.score > 0 ? 6 : nil
        after(1) { [self] in waiting = true } // so a late swing at the last hamster doesn't start a new game
    }
}
