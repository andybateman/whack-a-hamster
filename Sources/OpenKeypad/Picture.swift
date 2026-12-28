import AppKit
import ImageIO

/// What one key shows. Put a brave Face on it.
public struct Face: Equatable, Sendable {
    public var text: String?, colour: String?, textColour: String?, image: String?
    public init(text: String? = nil, colour: String? = nil, textColour: String? = nil, image: String? = nil) {
        self.text = text; self.colour = colour; self.textColour = textColour; self.image = image
    }
}

public enum Picture {
    /// Draws a key at the panel's own size. A bad colour or missing picture gets reported and drawn around. It's never fatal.
    public static func key(_ face: Face, size: Int = 118, problem: (String) -> Void = { _ in }) -> CGImage {
        func colour(_ s: String?, _ fallback: CGColor) -> CGColor {
            guard let s else { return fallback }
            if let c = parse(colour: s) { return c }
            problem("\"\(s)\" is not a colour like #2266dd"); return fallback
        }
        let background = colour(face.colour, CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1))
        let ink = colour(face.textColour, CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        let full = CGRect(x: 0, y: 0, width: size, height: size)
        let ctx = context(size, size)
        ctx.setFillColor(background); ctx.fill(full)
        // A film's first frame is its still, for whenever the whole panel is drawn
        if let path = face.image {
            let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
            if let source = CGImageSourceCreateWithURL(url as CFURL, nil), let i = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: size * 4,
            ] as CFDictionary) {
                ctx.draw(fill(i, size), in: full)
            } else { problem("could not read the picture \(path)") }
        }
        if let text = face.text, !text.isEmpty { draw(text, ink, size, ctx) }
        return ctx.makeImage()!
    }

    public static func canvas(_ w: Int, _ h: Int, _ body: (CGContext) -> Void) -> CGImage {
        let c = context(w, h)
        c.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: w, height: h))
        body(c)
        return c.makeImage()!
    }

    /// The whole panel. The device counts down from the top and Core Graphics counts up from the bottom, so y gets flipped.
    static func panel(_ l: Layout, _ faces: [Int: CGImage]) -> CGImage {
        canvas(l.width, l.height) { ctx in
            for (i, r) in l.keys.enumerated() {
                guard let f = faces[i + 1] else { continue }
                ctx.draw(f, in: CGRect(x: r.x, y: l.height - r.y - r.height, width: r.width, height: r.height))
            }
        }
    }

    /// Fills a square key, cropping what doesn't fit.
    static func fill(_ i: CGImage, _ size: Int) -> CGImage {
        let s = max(CGFloat(size) / CGFloat(i.width), CGFloat(size) / CGFloat(i.height)), w = CGFloat(i.width) * s, h = CGFloat(i.height) * s
        return canvas(size, size) { $0.draw(i, in: CGRect(x: (CGFloat(size) - w) / 2, y: (CGFloat(size) - h) / 2, width: w, height: h)) }
    }

    /// The best quality that fits the panel's 65,535 byte limit. Don't bite off more than it can chew.
    static func jpeg(_ image: CGImage) throws -> [UInt8] {
        for quality in [0.95, 0.85, 0.7, 0.5, 0.3, 0.1] {
            let data = NSMutableData()
            guard let d = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil) else { break }
            CGImageDestinationAddImage(d, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
            guard CGImageDestinationFinalize(d) else { break }
            if data.length <= Wire.maxImageBytes { return [UInt8](data as Data) }
        }
        throw KeypadError.image("could not make a JPEG small enough for the panel")
    }

    static func parse(colour s: String) -> CGColor? {
        var h = s.hasPrefix("#") ? String(s.dropFirst()) : s
        if h.count == 3 { h = h.map { "\($0)\($0)" }.joined() }
        guard h.count == 6, h.allSatisfy(\.isHexDigit), let v = Int(h, radix: 16) else { return nil }
        return CGColor(srgbRed: CGFloat(v >> 16) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
    }

    static func context(_ w: Int, _ h: Int) -> CGContext {
        CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    }

    /// Centred and as large as fits, up to a third of the key.
    private static func draw(_ text: String, _ ink: CGColor, _ size: Int, _ ctx: CGContext) {
        let room = CGFloat(size) - 12, centred = NSMutableParagraphStyle()
        centred.alignment = .center
        var points = CGFloat(size) / (text.count <= 2 ? 1.7 : 3)
        var string: NSAttributedString, box: CGSize
        repeat {
            string = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: points, weight: .semibold),
                                                                   .foregroundColor: NSColor(cgColor: ink) ?? .white, .paragraphStyle: centred])
            box = string.size()
            points -= 1
        } while points > 8 && (box.width > room || box.height > room)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        string.draw(in: CGRect(x: 6, y: max(0, (CGFloat(size) - box.height) / 2), width: room, height: min(box.height, CGFloat(size))))
        NSGraphicsContext.restoreGraphicsState()
    }
}
