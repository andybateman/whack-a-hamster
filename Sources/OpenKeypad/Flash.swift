import CoreGraphics
import Foundation

/// Two pulses of colour over the whole panel. Two in 0.8 seconds is under the usual safe limit of three a second: it's a warning, not a disco.
struct Flash {
    let colour: CGColor, start: UInt64, seconds: Double

    /// How strong the colour is, nil once it's over. Full on at once, so it lands with the press, then fades and does it again.
    func strength(at now: UInt64) -> Double? {
        let part = Double(now - min(now, start)) / 1e9 / seconds
        return part >= 1 ? nil : 0.75 * (1 - (part * 2).truncatingRemainder(dividingBy: 1))
    }

    func over(_ i: CGImage, _ strength: Double) -> CGImage {
        Picture.canvas(i.width, i.height) { c in
            let all = CGRect(x: 0, y: 0, width: i.width, height: i.height)
            c.draw(i, in: all)
            c.setAlpha(strength); c.setFillColor(colour); c.fill(all)
        }
    }
}
