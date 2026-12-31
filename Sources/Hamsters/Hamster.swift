import CoreGraphics
import Foundation
import OpenKeypad

/// The star of the show, drawn in code at one key's size. No hamsters were harmed, only mildly inconvenienced.
public enum Hamster {
    static let size = 118, fps = 24.0
    private static let full = CGRect(x: 0, y: 0, width: 118, height: 118), burrow = CGRect(x: 10, y: 8, width: 98, height: 36)

    struct Pose { var up = 1.0, blink = false, look = 0.0, tilt = 0.0, squash = 0.0, dizzy = false, grin = false, bunny = false, sad = false, disguise = false, critter = Critter.hamster }

    private static func colour(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }
    private static func oval(_ c: CGContext, _ x: Double, _ y: Double, _ w: Double, _ h: Double, _ k: CGColor) {
        c.setFillColor(k); c.fillEllipse(in: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h))
    }

    /// The app's icon and the picture in its window, drawn at any size from the same code. He scales well, for a hamster.
    public static func portrait(_ pixels: Int, rounded: Bool = false) -> CGImage {
        let c = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let s = Double(pixels), box = rounded ? CGRect(x: s * 0.1, y: s * 0.1, width: s * 0.8, height: s * 0.8) : CGRect(x: 0, y: 0, width: s, height: s)
        c.addPath(CGPath(roundedRect: box, cornerWidth: box.width * 0.225, cornerHeight: box.width * 0.225, transform: nil)); c.clip()
        c.translateBy(x: box.minX, y: box.minY); c.scaleBy(x: box.width / 118, y: box.width / 118)
        paint(c, Ground.all[1], Pose(grin: true))
        return c.makeImage()!
    }

    private static func paint(_ c: CGContext, _ g: Ground, _ pose: Pose?) {
        g.draw(c)
        if g.tank { drawTank(c) } else {
            oval(c, burrow.midX, burrow.midY, burrow.width + 12, burrow.height + 10, colour(0.50, 0.33, 0.17))
            oval(c, burrow.midX, burrow.midY, burrow.width, burrow.height, colour(0.13, 0.07, 0.03))
        }
        if g.tank, let pose { splash(c, 1 - pose.up) } // before whoever it is, so the water stays behind them and off their face
        if let pose, pose.bunny || pose.disguise { drawBunny(pose, c) } else if let pose, pose.critter == .possum { drawPossum(pose, c) } else if let pose { draw(pose, c) }
    }

    /// The water tank, seen from just above: the barrel going off the bottom of the key, its rim, and water with a bit of sky in it.
    /// The opening is the burrow's size exactly, so whoever climbs out is cut off at the same lip. Tanks for the memories.
    private static func drawTank(_ c: CGContext) {
        c.setFillColor(colour(0.07, 0.33, 0.27)); c.fill(CGRect(x: burrow.minX - 6, y: 0, width: burrow.width + 12, height: burrow.midY))
        oval(c, burrow.midX, burrow.midY, burrow.width + 12, burrow.height + 10, colour(0.14, 0.50, 0.41))
        oval(c, burrow.midX, burrow.midY, burrow.width + 4, burrow.height + 3, colour(0.05, 0.25, 0.21))
        oval(c, burrow.midX, burrow.midY, burrow.width, burrow.height, colour(0.05, 0.12, 0.17))
        oval(c, burrow.midX + 14, burrow.midY - 6, 50, 11, colour(0.36, 0.50, 0.62, 0.55))
        oval(c, burrow.midX - 26, burrow.midY + 5, 14, 4, colour(0.36, 0.50, 0.62, 0.4))
    }

    /// The water's side of the story. Whoever is part way through the surface, coming or going, throws up foam and a few drops. The
    /// lower they are the further the drops have flown, and they land as the head goes under. Making a splash, for once, isn't a compliment.
    /// It's drawn behind them and wider than they are, so it shows round the edges and never across a face.
    private static func splash(_ c: CGContext, _ under: Double) {
        guard under > 0.08 else { return }
        let d = min(1, under), lift = sin(d * .pi)
        oval(c, burrow.midX, burrow.midY + 6, 64 + lift * 32, 6 + lift * 7, colour(0.86, 0.94, 1, 0.75 * lift))
        for n in 0..<6 {
            let side = n % 2 == 0 ? -1.0 : 1.0, rank = Double(n / 2), size = 7 - rank - d * 2
            oval(c, burrow.midX + side * (30 + rank * 9 + d * 8), burrow.midY + 8 + lift * (20 + rank * 9), size, size * 1.25, colour(0.62, 0.80, 0.93, 0.9))
        }
    }

    /// Two rings spreading across the tank and fading, for the moment after somebody's gone under.
    private static func ripples(_ c: CGContext, _ part: Double) {
        c.setLineWidth(2.5)
        for delay in [0.0, 0.3] where part > delay {
            let p = (part - delay) / (1 - delay), w = burrow.width * (0.25 + 0.65 * p), h = burrow.height * (0.25 + 0.65 * p)
            c.setStrokeColor(colour(0.70, 0.86, 0.96, 0.8 * (1 - p)))
            c.strokeEllipse(in: CGRect(x: burrow.midX - w / 2, y: burrow.midY - h / 2, width: w, height: h))
        }
    }

    /// The frames that go on the end of a film when it finishes with somebody sinking. Only tanks have water, so burrows get none.
    private static func settles(_ g: Ground) -> [CGImage] { g.tank ? frames(0.35) { _, part in scene(g) { ripples($0, part) } } : [] }

    /// Grass, a burrow and whoever's in it.
    static func scene(_ g: Ground, _ pose: Pose? = nil, tint: CGColor? = nil, extra: (CGContext) -> Void = { _ in }) -> CGImage {
        Picture.canvas(size, size) { c in
            paint(c, g, pose)
            extra(c)
            if let tint { c.setFillColor(tint); c.fill(full) }
        }
    }

    private static func draw(_ p: Pose, _ c: CGContext) {
        c.saveGState(); defer { c.restoreGState() }
        // He's only visible above the front lip of the burrow. The rest is on a need to burrow basis
        let window = CGMutablePath()
        window.addRect(CGRect(x: 0, y: burrow.midY, width: 118, height: 118)); window.addEllipse(in: burrow)
        c.addPath(window); c.clip()
        c.translateBy(x: 59, y: 62 - (1 - p.up) * 84); c.rotate(by: p.tilt); c.scaleBy(x: 1 + p.squash * 0.25, y: 1 - p.squash * 0.35)
        let fur = colour(0.88, 0.58, 0.24), dark = colour(0.62, 0.36, 0.13), cream = colour(1, 0.93, 0.80), pink = colour(0.98, 0.62, 0.62), ink = colour(0.10, 0.06, 0.04)
        oval(c, 0, -32, 72, 70, fur); oval(c, 0, -36, 46, 54, cream)
        for x in [-26.0, 26] { oval(c, x, 30, 24, 24, dark); oval(c, x, 29, 14, 14, pink) }
        oval(c, 0, 4, 80, 64, fur)
        for x in [-20.0, 20] { oval(c, x, -8, 38, 32, cream) }
        for x in [-29.0, 29] { oval(c, x, -8, 13, 9, colour(1, 0.55, 0.50, 0.7)) }
        for x in [-17.0, 17] {
            c.setStrokeColor(ink); c.setLineWidth(3.5); c.setLineCap(.round)
            if p.dizzy {
                for d in [-5.0, 5] { c.move(to: CGPoint(x: x - 5, y: 12 - d)); c.addLine(to: CGPoint(x: x + 5, y: 12 + d)) }
                c.strokePath()
            } else if p.blink {
                c.move(to: CGPoint(x: x - 6, y: 11)); c.addLine(to: CGPoint(x: x + 6, y: 11)); c.strokePath()
            } else {
                oval(c, x + p.look * 2, 12, 14, 17, ink); oval(c, x + p.look * 4 + 2, 16, 5, 5, colour(1, 1, 1))
            }
        }
        if p.grin || p.dizzy { oval(c, 0, -13, 16, p.dizzy ? 12 : 16, colour(0.45, 0.10, 0.10)) }
        c.setFillColor(colour(1, 1, 1)); c.fill(CGRect(x: -5, y: -16, width: 4.5, height: 9)); c.fill(CGRect(x: 0.5, y: -16, width: 4.5, height: 9))
        oval(c, 0, -2, 11, 8, pink)
        for x in [-23.0, 23] { oval(c, x, -29, 17, 13, pink) }
    }

    /// The possum, for possum mode: grey, pointy ears, a stripe down his nose and a tail he's rather proud of. Playing possum won't save him.
    private static func drawPossum(_ p: Pose, _ c: CGContext) {
        c.saveGState(); defer { c.restoreGState() }
        let window = CGMutablePath()
        window.addRect(CGRect(x: 0, y: burrow.midY, width: 118, height: 118)); window.addEllipse(in: burrow)
        c.addPath(window); c.clip()
        c.translateBy(x: 59, y: 60 - (1 - p.up) * 88); c.rotate(by: p.tilt); c.scaleBy(x: 1 + p.squash * 0.25, y: 1 - p.squash * 0.35)
        let fur = colour(0.60, 0.60, 0.66), dark = colour(0.33, 0.33, 0.39), pale = colour(0.93, 0.92, 0.90), pink = colour(0.98, 0.62, 0.68), ink = colour(0.08, 0.07, 0.10)
        c.saveGState(); c.translateBy(x: 37, y: -14); c.rotate(by: -0.45); oval(c, 0, 0, 20, 52, colour(0.16, 0.15, 0.18)); c.restoreGState() // the tail, bushy and black
        oval(c, 0, -32, 70, 70, fur); oval(c, 0, -36, 42, 54, pale)
        for side in [-1.0, 1] {
            c.saveGState(); c.translateBy(x: side * 25, y: 26); c.rotate(by: side * -0.38)
            oval(c, 0, 10, 24, 38, dark); oval(c, 0, 9, 12, 25, pink); c.restoreGState()
        }
        oval(c, 0, 4, 78, 62, fur)
        oval(c, 0, 25, 9, 22, dark)
        oval(c, 0, -10, 46, 34, pale)
        for x in [-27.0, 27] { oval(c, x, -6, 12, 8, colour(1, 0.55, 0.60, 0.6)) }
        for x in [-17.0, 17] {
            c.setStrokeColor(ink); c.setLineWidth(3.5); c.setLineCap(.round)
            if p.dizzy {
                for d in [-5.0, 5] { c.move(to: CGPoint(x: x - 5, y: 12 - d)); c.addLine(to: CGPoint(x: x + 5, y: 12 + d)) }
                c.strokePath()
            } else if p.blink {
                c.move(to: CGPoint(x: x - 6, y: 11)); c.addLine(to: CGPoint(x: x + 6, y: 11)); c.strokePath()
            } else {
                oval(c, x + p.look * 2, 12, 15, 18, ink); oval(c, x + p.look * 4 + 2, 16, 5, 5, colour(1, 1, 1))
            }
        }
        c.setStrokeColor(dark); c.setLineWidth(1.5)
        for side in [-1.0, 1] { for lift in [-4.0, 2] { c.move(to: CGPoint(x: side * 12, y: -8)); c.addLine(to: CGPoint(x: side * 34, y: -8 + lift)) } }
        c.strokePath()
        if p.grin || p.dizzy { oval(c, 0, -15, 14, p.dizzy ? 10 : 13, colour(0.45, 0.10, 0.10)) }
        oval(c, 0, -3, 14, 10, pink)
        for x in [-23.0, 23] { oval(c, x, -29, 17, 13, pink) }
    }

    /// The one we like. White, long ears and a bow, so nobody can say they weren't warned. Bonking bunnies is a bad hare day.
    private static func drawBunny(_ p: Pose, _ c: CGContext) {
        c.saveGState(); defer { c.restoreGState() }
        let window = CGMutablePath()
        window.addRect(CGRect(x: 0, y: burrow.midY, width: 118, height: 118)); window.addEllipse(in: burrow)
        c.addPath(window); c.clip()
        c.translateBy(x: 59, y: (p.disguise ? 45 : 50) - (1 - p.up) * 92); c.rotate(by: p.tilt); c.scaleBy(x: 1 + p.squash * 0.25, y: 1 - p.squash * 0.35)
        let fur = colour(0.98, 0.97, 1), shade = colour(0.84, 0.84, 0.92), pink = colour(1, 0.60, 0.72), ink = colour(0.10, 0.06, 0.12)
        let possum = p.critter == .possum, suit = possum ? colour(0.60, 0.60, 0.66) : colour(0.88, 0.58, 0.24)
        oval(c, 0, -30, p.disguise ? 72 : 60, 66, p.disguise ? suit : shade)
        for side in [-1.0, 1] {
            c.saveGState(); c.translateBy(x: side * (p.disguise ? 13 : 15), y: p.disguise ? 32 : 24); c.rotate(by: side * (p.sad ? -1.5 : -0.16)) // ears tell you everything
            oval(c, 0, 18, 19, 48, fur); oval(c, 0, 17, 9, 35, pink); c.restoreGState()
        }
        if p.disguise { drawHood(c, suit, ink, possum) }
        oval(c, 0, p.disguise ? -3 : 4, p.disguise ? 60 : 68, p.disguise ? 44 : 56, fur)
        c.translateBy(x: 0, y: p.disguise ? -5 : 0)
        for x in [-15.0, 15] {
            if p.blink {
                c.setStrokeColor(ink); c.setLineWidth(3.5); c.setLineCap(.round)
                c.move(to: CGPoint(x: x - 6, y: 9)); c.addLine(to: CGPoint(x: x + 6, y: 9)); c.strokePath()
            } else { oval(c, x + p.look * 2, 9, 13, 16, ink); oval(c, x + p.look * 4 + 2, 13, 5, 5, colour(1, 1, 1)) }
            oval(c, x * 1.6, -6, 12, 8, colour(1, 0.65, 0.75, 0.8))
            if p.sad { oval(c, x, -7, 7, 12, colour(0.35, 0.70, 1)) }
        }
        oval(c, 0, -3, 9, 7, pink)
        if p.sad { oval(c, 0, -15, 12, 8, ink) } else {
            let teeth = CGRect(x: -4, y: -17, width: 8, height: 9)
            c.setFillColor(colour(1, 1, 1)); c.setStrokeColor(shade); c.setLineWidth(1); c.fill(teeth); c.stroke(teeth)
        }
        for side in [-1.0, 1] { oval(c, side * 9, -26, 17, 13, colour(0.95, 0.25, 0.45)) }
        oval(c, 0, -26, 8, 9, colour(0.75, 0.10, 0.30))
    }

    /// A hamster onesie: his face on the hood, his ears on top and his paws at the front. Her own ears are where the plan falls down.
    /// In possum mode it's a possum onesie, with pointier ears. Same tailor.
    private static func drawHood(_ c: CGContext, _ suit: CGColor, _ ink: CGColor, _ possum: Bool) {
        let trim = possum ? colour(0.33, 0.33, 0.39) : colour(0.62, 0.36, 0.13), cream = possum ? colour(0.93, 0.92, 0.90) : colour(1, 0.93, 0.80), pink = colour(0.98, 0.62, 0.62)
        for x in [-33.0, 33] { oval(c, x, possum ? 38 : 34, possum ? 22 : 27, possum ? 34 : 27, trim); oval(c, x, possum ? 37 : 33, possum ? 11 : 16, possum ? 22 : 16, pink) }
        oval(c, 0, 9, 90, 78, suit)
        for x in [-9.0, 9] { oval(c, x, 24, 20, 13, cream) }
        for x in [-17.0, 17] { oval(c, x, 34, 10, 12, ink); oval(c, x + 2, 37, 4, 4, colour(1, 1, 1)) }
        oval(c, 0, 28, 9, 6, pink)
        for x in [-31.0, 31] { oval(c, x, -24, 17, 13, pink) }
    }

    /// Oh no. Red all over, floppy ears and a life gone.
    static func hurt(on g: Ground = Ground.all[0]) -> Film? {
        let word = Picture.key(Face(text: "OH NO!", colour: "#c21807", textColour: "#ffffff"))
        return film(frames(0.9) { t, part in
            if t < 0.15 { return word }
            let sink = max(0, (part - 0.7) / 0.3)
            return scene(g, Pose(up: 1 - sink, tilt: sin(t * 14) * 0.07, bunny: true, sad: true), tint: colour(0.85, 0, 0, 0.4 * (1 - part)))
        } + settles(g) + [scene(g)])
    }

    /// Drawn at the full rate unless told otherwise. Dancing looks fine at half and costs half.
    private static func frames(_ seconds: Double, _ rate: Double = fps, _ body: (_ t: Double, _ part: Double) -> CGImage) -> [CGImage] {
        let n = max(2, Int((seconds * rate).rounded()))
        return (0..<n).map { body(Double($0) / rate, Double($0) / Double(n - 1)) }
    }
    private static func film(_ f: [CGImage], loops: Bool = false) -> Film? { Film(f, every: 1 / (loops ? 12 : fps), loops: loops) }

    /// Up in a flash (his ears show from the very first frame, as that's what starts the clock), a good look round, then back down just as time runs out.
    static func visit(_ seconds: Double, _ who: Burrows.Who = .hamster, as critter: Critter = .hamster, on g: Ground = Ground.all[0]) -> Film? {
        film(frames(seconds) { t, _ in
            let rise = min(1, (t + 0.05) / 0.12), sink = min(1, max(0, (seconds - t) / 0.16)), bounce = t < 0.3 ? sin(t / 0.3 * .pi) * 0.08 : 0
            return scene(g, Pose(up: min(rise, sink) + bounce, blink: (0.55...0.65).contains(t), look: t < 0.3 ? 0 : sin((t - 0.3) * 7),
                tilt: sin(t * 9) * 0.05, bunny: who == .bunny, disguise: who == .disguised, critter: critter))
        } + [scene(g)]) // no ripples here: a hit or a getaway always takes over before the end, and each has its own
    }

    /// Ways for a hamster to have a bad day. All of them are back at work within the second.
    enum Hit: CaseIterable {
        case pow, boing, zap, splat, poof

        var word: (String, paper: String, ink: String) {
            switch self {
            case .pow: return ("POW!", "#ffd21a", "#c21807")
            case .boing: return ("BOING!", "#7fe0ff", "#0b3d91")
            case .zap: return ("ZAP!", "#fff36b", "#5a00b3")
            case .splat: return ("SPLAT!", "#ffb3d1", "#a3004f")
            case .poof: return ("POOF!", "#d9c2ff", "#3f1f80")
            }
        }
    }

    /// A big bright word on the very first frame so the hit lands with your finger, then he gets what's coming.
    static func hit(_ kind: Hit, as critter: Critter = .hamster, on g: Ground = Ground.all[0]) -> Film? {
        let (text, paper, ink) = kind.word, word = Picture.key(Face(text: text, colour: paper, textColour: ink))
        return film(frames(0.5) { t, part in
            if t < 0.1 {
                return Picture.canvas(size, size) { c in
                    c.setFillColor(colour(1, 1, 1)); c.fill(full)
                    star(c, 59, 59, t < 0.04 ? 78 : 92)
                    c.setBlendMode(.multiply); c.draw(word, in: full)
                }
            }
            let p = (t - 0.1) / 0.4, sink = max(0, (part - 0.6) / 0.4)
            switch kind {
            case .pow: return seesStars(g, critter, t, sink)
            case .boing: return scene(g, Pose(up: 0.9 + p * 1.5, tilt: p * 9, grin: true, critter: critter)) // up, up and away
            case .zap: return zapped(g, critter, t, p, sink)
            case .splat: return pied(g, critter, p, sink)
            case .poof: return vanishes(g, critter, p)
            }
        } + (kind == .boing || kind == .poof ? [] : settles(g)) + [scene(g)]) // those two leave by air, so the water's left in peace
    }

    private static func seesStars(_ g: Ground, _ critter: Critter, _ t: Double, _ sink: Double) -> CGImage {
        scene(g, Pose(up: 0.92 - sink, tilt: sin(t * 30) * 0.12, squash: max(0, 1 - (t - 0.1) / 0.12), dizzy: true, critter: critter)) { c in
            for n in 0..<5 where sink < 0.8 {
                let a = t * 9 + Double(n) * 2 * .pi / 5
                star(c, 59 + cos(a) * 44, 98 + sin(a) * 9 - sink * 40, 9)
            }
        }
    }

    /// Hair raising. The bolts flicker and he shakes.
    private static func zapped(_ g: Ground, _ critter: Critter, _ t: Double, _ p: Double, _ sink: Double) -> CGImage {
        let on = Int(t * fps) % 2 == 0
        return scene(g, Pose(up: 0.95 - sink, look: on ? 1 : -1, tilt: on ? 0.13 : -0.13, grin: true, critter: critter), tint: on && p < 0.6 ? colour(0.35, 0.1, 0.8, 0.35) : nil) { c in
            guard p < 0.7 else { return }
            c.setStrokeColor(colour(1, 0.95, 0.3)); c.setLineWidth(5); c.setLineJoin(.round)
            for side in [-1.0, 1] {
                let x = 59 + side * (on ? 46 : 50)
                c.move(to: CGPoint(x: x, y: 114)); c.addLine(to: CGPoint(x: x - 9, y: 88)); c.addLine(to: CGPoint(x: x + 7, y: 86)); c.addLine(to: CGPoint(x: x - 4, y: 56))
            }
            c.strokePath()
        }
    }

    /// Custard pie, straight in the face. It slides off as he goes down.
    private static func pied(_ g: Ground, _ critter: Critter, _ p: Double, _ sink: Double) -> CGImage {
        scene(g, Pose(up: 0.95 - sink, blink: p < 0.45, squash: max(0, 0.5 - p), grin: p >= 0.45, critter: critter)) { c in
            let y = 68 - p * 34 - sink * 60, cream = colour(1, 0.97, 0.88)
            guard sink < 0.7 else { return }
            for n in 0..<9 {
                let a = Double(n) * 2 * .pi / 9, r = 27 + Double(n % 3) * 5
                oval(c, 59 + cos(a) * r, y + sin(a) * r * 0.8, 21, 21, cream)
            }
            oval(c, 59, y, 62, 50, cream)
            oval(c, 59, y + 6, 14, 14, colour(0.9, 0.1, 0.15)) // with a cherry on top
        }
    }

    /// Gone in a puff of smoke, stars and all. Now you see him.
    private static func vanishes(_ g: Ground, _ critter: Critter, _ p: Double) -> CGImage {
        scene(g, p < 0.25 ? Pose(up: 0.95, blink: true, critter: critter) : nil) { c in
            for n in 0..<8 {
                let a = Double(n) * .pi / 4, d = 10 + p * 38, r = 46 * (1 - p)
                oval(c, 59 + cos(a) * d, 64 + sin(a) * d, r, r, colour(0.92, 0.88, 1, 1 - p * 0.6))
            }
            for n in 0..<5 { let a = Double(n) * 2 * .pi / 5 + p * 2; star(c, 59 + cos(a) * p * 50, 64 + sin(a) * p * 46, 8 * (1 - p) + 2) }
        }
    }

    /// Too slow, or the wrong burrow. A puff of dirt and a red cross.
    static func miss(gotAway: Bool, as critter: Critter = .hamster, on g: Ground = Ground.all[0]) -> Film? {
        film(frames(0.6) { t, part in
            let peek = gotAway ? Pose(up: 0.62 * sin(part * .pi), look: 0, tilt: sin(t * 25) * 0.08, grin: true, critter: critter) : nil // cheeky
            return scene(g, peek, tint: colour(0.85, 0, 0, 0.45 * (1 - part))) { c in
                for n in 0..<6 where !(gotAway && g.tank) { // a possum ducking back makes his own splash, and a puff here would cover him
                    let a = Double(n) / 5 * .pi, d = part * 46
                    oval(c, 59 + cos(a) * d, 32 + sin(a) * d, 13 * (1 - part), 13 * (1 - part), g.tank ? colour(0.62, 0.80, 0.93) : colour(0.55, 0.37, 0.2)) // dirt, or a splash
                }
                c.setStrokeColor(colour(1, 0.25, 0.2, 1 - part)); c.setLineWidth(9); c.setLineCap(.round)
                for d in [-13.0, 13] { c.move(to: CGPoint(x: 46, y: 90 - d)); c.addLine(to: CGPoint(x: 72, y: 90 + d)) }
                c.strokePath()
            }
        } + (gotAway ? settles(g) : []) + [scene(g)])
    }

    /// Bobbing about, for the title and the end. A bit of hamdancing.
    static func dance(_ offset: Double = 0, bunny: Bool = false, as critter: Critter = .hamster, on g: Ground = Ground.all[0]) -> Film? {
        film(frames(1.6, 12) { t, _ in
            let a = t / 1.6 * 2 * .pi + offset
            return scene(g, Pose(up: 0.95 + sin(a * 2) * 0.07, blink: (1.2...1.3).contains(t), look: sin(a), tilt: sin(a) * 0.16, grin: true, bunny: bunny, critter: critter))
        }, loops: true)
    }

    /// Seeing stars, round and round. For the last screen, where he's had enough.
    static func dizzy(as critter: Critter = .hamster, on g: Ground) -> Film? {
        film(frames(1.5, 12) { t, _ in
            let turn = t / 1.5 * 2 * .pi
            return scene(g, Pose(up: 0.92, tilt: sin(turn * 2) * 0.12, dizzy: true, critter: critter)) { c in
                for n in 0..<5 { let a = turn + Double(n) * 2 * .pi / 5; star(c, 59 + cos(a) * 44, 98 + sin(a) * 9, 9) }
            }
        }, loops: true)
    }

    /// A card that fills from the bottom while you hold it, so you can see it coming and let go.
    static func fill(_ empty: CGImage, _ filled: CGImage, _ seconds: Double) -> Film? {
        film(frames(seconds) { _, part in
            Picture.canvas(size, size) { c in
                c.draw(empty, in: full)
                c.clip(to: CGRect(x: 0, y: 0, width: 118, height: 118 * part))
                c.draw(filled, in: full)
            }
        })
    }

    /// A card that lands big and settles, for the countdown and the score.
    static func land(_ words: CGImage) -> Film? {
        film(frames(0.3) { _, part in
            let s = 1 + (1 - part) * (1 - part) * 1.6, w = Double(size) * s
            return Picture.canvas(size, size) { $0.draw(words, in: CGRect(x: 59 - w / 2, y: 59 - w / 2, width: w, height: w)) }
        })
    }

    private static func star(_ c: CGContext, _ x: Double, _ y: Double, _ r: Double) {
        for n in 0..<10 {
            let a = Double(n) * .pi / 5 + .pi / 2, d = n % 2 == 0 ? r : r * 0.45, p = CGPoint(x: x + cos(a) * d, y: y + sin(a) * d)
            if n == 0 { c.move(to: p) } else { c.addLine(to: p) }
        }
        c.closePath(); c.setFillColor(colour(1, 0.88, 0.2)); c.fillPath()
    }
}
