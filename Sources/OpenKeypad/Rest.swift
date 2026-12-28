import Foundation

/// When to dim and blank the panel, so an icon left up for weeks doesn't come back to haunt us. Seconds without a press. 0 means never.
public struct Rest: Equatable, Sendable {
    public var dimAfter, blankAfter: Double
    public init(dimAfter: Double = 180, blankAfter: Double = 600) { self.dimAfter = dimAfter; self.blankAfter = blankAfter }

    /// Looping films hold still after this long without a press. Dancing for nobody is a waste of electricity.
    public var stillAfter = 30.0

    enum Level: Equatable { case awake, dim, blank }
    static let dimPercent = 15

    func level(idle: Double) -> Level {
        if blankAfter > 0, idle >= blankAfter { return .blank }
        return dimAfter > 0 && idle >= dimAfter ? .dim : .awake
    }

    /// Finding the panel at exactly our dim level means something died before it could turn the lights back up. 70 is what mine came with.
    static func normal(read: Int) -> Int { read == dimPercent ? 70 : read }

    static func brightness(_ level: Level, normal: Int) -> Int { level == .awake ? normal : min(normal, dimPercent) }
}

/// Keeps track of how long the panel's been left alone. Idle hands, basically.
struct Idle {
    private var lastPress: Date, screenOffSince: Date?

    init(at now: Date) { lastPress = now }

    mutating func pressed(at now: Date) { lastPress = now }

    /// The panel lost our pictures: a replug, a real wake or the Mac waking itself in the background.
    /// Real wake: time asleep doesn't count as time without a press. Background wake: presses from before don't count.
    mutating func restarted(at now: Date, screenOff: Bool) {
        if screenOff { screenOffSince = now } else { lastPress = now }
    }

    func calm(at now: Date, rest: Rest) -> Bool { rest.stillAfter > 0 && now.timeIntervalSince(lastPress) >= rest.stillAfter }

    /// While the Mac's own screen is off the panel stays black until a press. A sleeping Mac wakes itself now and then
    /// and nobody needs a night light that says 1, 2, 3.
    mutating func level(at now: Date, screenOff: Bool, holding: Bool, rest: Rest) -> Rest.Level {
        if holding { lastPress = now }
        if screenOff {
            let since = screenOffSince ?? now
            screenOffSince = since
            if lastPress <= since { return .blank }
        } else if screenOffSince != nil {
            screenOffSince = nil
            lastPress = now
        }
        return rest.level(idle: now.timeIntervalSince(lastPress))
    }
}

/// Turns the set of held buttons into presses. The press that wakes a blank panel is left out: you couldn't see the button,
/// so it was a shot in the dark.
struct Presses {
    private(set) var held = Set<String>()
    private var ignored = Set<String>()

    mutating func update(held now: Set<String>, in before: Set<String>, blank: Bool) -> (up: [String], down: [String], pressed: Bool) {
        let released = before.subtracting(now), new = now.subtracting(before)
        held.subtract(released); held.formUnion(new)
        let up = released.subtracting(ignored)
        ignored.subtract(released)
        if blank { ignored.formUnion(new) }
        return (up.sorted(), blank ? [] : new.sorted(), !new.isEmpty)
    }
}
