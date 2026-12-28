import CoreGraphics
import Foundation
import ImageIO

/// A moving picture for one key, from pictures drawn in code. Encoded once then looped, so it reely doesn't cost much to play.
public struct Film: Sendable {
    static let fps = 24.0, longest = 30.0
    let frames: [[UInt8]], ends: [Double], loops: Bool
    /// Tells the keypad this is the same showing, so changing one key doesn't restart the others.
    let id = UUID()

    /// A film from pictures drawn in code, for the whole panel or one key. Frames that look the same are merged,
    /// so standing still costs nothing. nil if there's nothing to show.
    /// Without `loops` it plays once and holds the last frame. No encore.
    public init?(_ pictures: [CGImage], every seconds: Double, loops: Bool = true) {
        var frames: [[UInt8]] = [], ends: [Double] = []
        for (i, p) in pictures.enumerated() {
            guard let jpeg = try? Picture.jpeg(p) else { return nil }
            let end = Double(i + 1) * seconds
            if jpeg == frames.last { ends[ends.count - 1] = end } else { frames.append(jpeg); ends.append(end) }
        }
        guard !frames.isEmpty else { return nil }
        self.frames = frames; self.ends = ends; self.loops = loops
    }

    /// Frames spread evenly through the film, for checking the art without the panel.
    public func stills(_ n: Int) -> [CGImage] {
        (0..<n).compactMap { i in
            image((2 * i + 1) * frames.count / (2 * n))
        }
    }

    func image(_ n: Int) -> CGImage? {
        CGDataProvider(data: Data(frames[n]) as CFData).flatMap { CGImage(jpegDataProviderSource: $0, decode: nil, shouldInterpolate: false, intent: .defaultIntent) }
    }

    /// Seconds until the next frame is due, nil if this one's the last.
    func wait(at seconds: Double) -> Double? {
        if !loops, seconds >= ends.last! { return nil }
        let t = seconds.truncatingRemainder(dividingBy: ends.last!)
        return ends.first { t < $0 }.map { $0 - t }
    }

    /// Which frame to show after this long. A slow panel skips frames instead of falling behind, so it's always on time.
    func frame(at seconds: Double) -> Int {
        if !loops, seconds >= ends.last! { return frames.count - 1 }
        let t = seconds.truncatingRemainder(dividingBy: ends.last!)
        return ends.firstIndex { t < $0 } ?? 0
    }
}
