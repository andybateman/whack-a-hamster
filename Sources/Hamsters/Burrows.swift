import Foundation

/// The rules of the game, with no panel in sight so they can be tested. It starts gently with one hamster, then the crowd grows
/// and hurries up all the way to 200. They're not great at queueing.
struct Burrows {
    /// The disguised one is a bunny in a hamster suit. Same rules, more regrets.
    enum Who { case hamster, bunny, disguised }
    struct Visit { let who: Who; var since: Date, until: Date }
    enum Event: Equatable { case pop(Int, Who, stay: Double), gotAway(Int) }
    enum Press: Equatable { case hit(Double), bunny, miss, ignored }

    private(set) var up: [Int: Visit] = [:], score = 0, lives = 3
    /// Burrows that have just seen some action. Pressing one again costs nothing and nobody else moves in yet.
    private var settling: [Int: Date] = [:], last = 0, lastWho = Who.hamster, due: Date

    init(at now: Date, score: Int = 0) { due = now; self.score = score }

    /// Slides from a gentle start to a very hard 200, by the same share each point. Then a bit further, for show-offs.
    private static func slide(_ from: Double, _ to: Double, _ score: Int) -> Double { from * pow(to / from, min(1.2, Double(score) / 200)) }

    /// How many hamsters can be up at once.
    static func crowd(_ score: Int) -> Int { 1 + [10, 30, 60, 100, 150].filter { score >= $0 }.count }
    /// Seconds between arrivals, give or take.
    static func gap(_ score: Int) -> Double { slide(1.1, 0.24, score) }
    /// Seconds each one stays up.
    static func stay(_ score: Int) -> Double { slide(2.2, 0.65, score) }
    /// The share of arrivals who are bunnies. None at first, so you can get your eye in.
    static func bunnies(_ score: Int) -> Double { score < 8 ? 0 : min(0.25, 0.12 + Double(score) / 1500) }

    /// The share of bunnies who come in disguise. Only past 100, when you think you know what a hamster looks like.
    static func disguises(_ score: Int) -> Double { score > 100 ? 0.5 : 0 }

    /// Call often. Says who's popped up and who got away. Bunnies leave without a fuss.
    mutating func tick(_ now: Date) -> [Event] {
        var events: [Event] = []
        settling = settling.filter { $0.value > now }
        for (k, v) in up.sorted(by: { $0.value.until < $1.value.until }) where v.until <= now && lives > 0 {
            leave(k, now)
            if v.who == .hamster { lives -= 1; events.append(.gotAway(k)) }
        }
        if lives > 0, now >= due, let k = (1...9).filter({ up[$0] == nil && settling[$0] == nil && $0 != last }).randomElement() {
            let friend = lastWho == .hamster && .random(in: 0..<1) < Burrows.bunnies(score)
            let who: Who = !friend ? .hamster : .random(in: 0..<1) < Burrows.disguises(score) ? .disguised : .bunny
            guard friend || up.values.filter({ $0.who == .hamster }).count < Burrows.crowd(score) else { return events }
            let stay = Burrows.stay(score)
            up[k] = Visit(who: who, since: now, until: now.addingTimeInterval(stay)); last = k; lastWho = who
            due = now.addingTimeInterval(Burrows.gap(score) * .random(in: 0.7...1.3))
            events.append(.pop(k, who, stay: stay))
        }
        return events
    }

    /// When he really appeared on the panel. The clock starts then and he gets his full stay, so our own delays cost you nothing.
    mutating func appeared(_ k: Int, _ at: Date) {
        guard let v = up[k], at > v.since else { return }
        up[k]!.until = v.until.addingTimeInterval(at.timeIntervalSince(v.since)); up[k]!.since = at
    }

    mutating func press(_ k: Int, _ now: Date) -> Press {
        if lives == 0 || settling[k] != nil || (up.isEmpty && settling.isEmpty == false) { return .ignored }
        guard let v = up[k] else {
            settling[k] = now.addingTimeInterval(0.5); lives -= 1
            return .miss
        }
        leave(k, now)
        if v.who != .hamster { lives -= 1; return .bunny }
        score += 1
        return .hit(now.timeIntervalSince(v.since))
    }

    private mutating func leave(_ k: Int, _ now: Date) {
        up[k] = nil; settling[k] = now.addingTimeInterval(0.5)
        due = max(due, now.addingTimeInterval(Burrows.gap(score) * 0.25))
    }
}
