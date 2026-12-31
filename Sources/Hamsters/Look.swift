import CoreGraphics
import Foundation
import OpenKeypad

/// Everything drawn for one mode, ready before it's needed so a hit never waits for the artist. Light reading for some, dark arts for others.
struct Look: Sendable {
    /// Everything that can happen on one kind of ground.
    struct Patch: Sendable {
        let ground: Ground, still: CGImage, hits: [Film?], gotAway: Film?, wrong: Film?, hurt: Film?
        init(_ g: Ground, _ critter: Critter) {
            ground = g; still = Hamster.scene(g); hits = Hamster.Hit.allCases.map { Hamster.hit($0, as: critter, on: g) }
            gotAway = Hamster.miss(gotAway: true, as: critter, on: g); wrong = Hamster.miss(gotAway: false, on: g); hurt = Hamster.hurt(on: g)
        }
    }
    enum Paint { case blue, grey, green, pink, gold }

    let mode: Mode, critter: Critter, patches: [Patch], dancer: Film?, dizzy: Film?, friend: Film?, counts: [Film?]

    init(_ mode: Mode, _ critter: Critter = .hamster) {
        let grounds = (mode == .light ? Ground.light : mode == .dark ? Ground.dark : Ground.all).map { $0.withTank(critter == .possum) }
        self.mode = mode; self.critter = critter
        patches = Look.together(grounds.count) { Patch(grounds[$0], critter) }
        dancer = Hamster.dance(as: critter, on: grounds[1])
        dizzy = Hamster.dizzy(as: critter, on: grounds[1])
        friend = Hamster.dance(1, bunny: true, on: grounds[4])
        counts = (1...3).map { Hamster.land(Look.card("\($0)", .blue, mode)) }
    }

    func card(_ text: String, _ paint: Paint) -> CGImage { Look.card(text, paint, mode) }

    private static func card(_ text: String, _ paint: Paint, _ mode: Mode) -> CGImage {
        let inks: [Paint: (light: (String, String), random: String, dark: (String, String))] = [
            .blue: (("#cfe2ff", "#0b3d91"), "#2266dd", ("#12307a", "#dbe7ff")),
            .grey: (("#f1f2f5", "#22252c"), "#333333", ("#1c1f26", "#d8dbe2")),
            .green: (("#c9f5d2", "#0d5a22"), "#22aa22", ("#0f5a24", "#d9ffe2")),
            .pink: (("#ffd0df", "#8f0f3c"), "#bb0033", ("#7a1038", "#ffe0ea")),
            .gold: (("#ffdf8a", "#6b3a00"), "#cc7700", ("#8a4b00", "#fff0d6"))
        ]
        let i = inks[paint]!, (paper, ink) = mode == .light ? i.light : mode == .dark ? i.dark : (i.random, "#ffffff")
        return Picture.key(Face(text: text, colour: paper, textColour: ink))
    }

    /// Many hands make light work. And dark.
    static func together<T: Sendable>(_ n: Int, _ make: @Sendable (Int) -> T) -> [T] {
        let lock = NSLock()
        nonisolated(unsafe) var out = [T?](repeating: nil, count: n)
        DispatchQueue.concurrentPerform(iterations: n) { i in
            let x = make(i)
            lock.lock(); out[i] = x; lock.unlock()
        }
        return out.map { $0! }
    }
}
