import CoreGraphics
import Foundation

/// Somewhere to dig. Each visit gets a different patch, so the grass is always greener somewhere.
struct Ground: Sendable {
    typealias RGB = (Double, Double, Double)
    enum Extra: Sendable { case none, flowers, mushrooms, pebbles, leaves }
    let grass: RGB, blades: RGB, extra: Extra, seed: Double
    var night = false
    /// Possums don't dig. Ours turn up in the emergency water tank, as one really did, so their hole is a green barrel with water in it.
    var tank = false

    func withTank(_ on: Bool) -> Ground { var g = self; g.tank = on; return g }

    static let all = [
        Ground(grass: (0.20, 0.52, 0.20), blades: (0.32, 0.68, 0.27), extra: .none, seed: 0),
        Ground(grass: (0.36, 0.60, 0.16), blades: (0.55, 0.78, 0.26), extra: .flowers, seed: 1),
        Ground(grass: (0.10, 0.44, 0.36), blades: (0.20, 0.62, 0.50), extra: .mushrooms, seed: 2),
        Ground(grass: (0.50, 0.50, 0.16), blades: (0.68, 0.68, 0.28), extra: .leaves, seed: 3),
        Ground(grass: (0.14, 0.38, 0.52), blades: (0.26, 0.56, 0.68), extra: .flowers, seed: 4),
        Ground(grass: (0.58, 0.46, 0.26), blades: (0.40, 0.56, 0.22), extra: .pebbles, seed: 5)
    ]
    /// One colour, different trimmings. All right for some lawns.
    static let light = same((0.74, 0.89, 0.58), blades: (0.52, 0.75, 0.38)), dark = same((0.06, 0.10, 0.17), blades: (0.13, 0.25, 0.32), night: true)

    private static func same(_ grass: RGB, blades: RGB, night: Bool = false) -> [Ground] {
        [Extra.none, .flowers, .mushrooms, .leaves, .flowers, .pebbles].enumerated().map { Ground(grass: grass, blades: blades, extra: $1, seed: Double($0) * 1.7, night: night) }
    }

    func draw(_ c: CGContext) {
        func k(_ x: RGB) -> CGColor { CGColor(srgbRed: x.0, green: x.1, blue: x.2, alpha: 1) }
        func oval(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ colour: RGB) {
            c.setFillColor(k(colour)); c.fillEllipse(in: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h))
        }
        c.setFillColor(k(grass)); c.fill(CGRect(x: 0, y: 0, width: 118, height: 118))
        c.setStrokeColor(k(blades)); c.setLineWidth(3); c.setLineCap(.round)
        for (i, p) in [(16.0, 98.0), (98, 88), (104, 54), (12, 62), (60, 108)].enumerated() {
            let x = p.0 + sin(seed * 2 + Double(i)) * 6, y = p.1 + cos(seed * 3 + Double(i)) * 5
            for lean in [-5.0, 0, 5] { c.move(to: CGPoint(x: x, y: y - 6)); c.addLine(to: CGPoint(x: x + lean, y: y + 4)) }
        }
        c.strokePath()
        for (i, p) in [(30.0, 108.0), (108, 106), (9, 80), (108, 70)].enumerated() {
            let (x, y) = p
            switch extra {
            case .none: break
            case .flowers:
                for n in 0..<5 { let a = Double(n) * 2 * .pi / 5; oval(x + cos(a) * 4, y + sin(a) * 4, 5, 5, i % 2 == 0 ? (1, 1, 1) : (1, 0.72, 0.85)) }
                oval(x, y, 4, 4, (1, 0.82, 0.2))
            case .mushrooms:
                oval(x, y - 4, 5, 9, (0.95, 0.90, 0.80)); oval(x, y + 1, 14, 9, (0.85, 0.18, 0.15)); oval(x - 3, y + 2, 3, 3, (1, 1, 1)); oval(x + 3, y + 1, 3, 3, (1, 1, 1))
            case .pebbles: oval(x, y, 11, 7, (0.72, 0.70, 0.66)); oval(x + 7, y - 3, 6, 4, (0.52, 0.50, 0.47))
            case .leaves: oval(x, y, 11, 6, i % 2 == 0 ? (0.86, 0.42, 0.12) : (0.78, 0.24, 0.12)); oval(x + 5, y - 5, 6, 9, (0.90, 0.62, 0.15))
            }
        }
        if night { for (x, y) in [(24.0, 84.0), (88, 104), (42, 112), (110, 92), (8, 106)] { oval(x + sin(seed + y) * 5, y, 2.5, 2.5, (1, 1, 0.85)) } }
    }
}
