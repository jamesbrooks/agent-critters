import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A straight (not premultiplied) 8-bit colour.
struct RGBA: Hashable, Sendable {
    var r: UInt8
    var g: UInt8
    var b: UInt8
    var a: UInt8

    init(_ r: UInt8, _ g: UInt8, _ b: UInt8, _ a: UInt8 = 255) {
        self.r = r; self.g = g; self.b = b; self.a = a
    }

    init(hex: UInt32, alpha: Double = 1) {
        self.init(UInt8(hex >> 16 & 255), UInt8(hex >> 8 & 255), UInt8(hex & 255), UInt8((alpha * 255).rounded()))
    }

    static let clear = RGBA(0, 0, 0, 0)

    /// Moves the colour a fraction `f` toward `other`, rounding like the prototype's `mix()`.
    func mix(_ other: RGBA, _ f: Double) -> RGBA {
        func m(_ x: UInt8, _ y: UInt8) -> UInt8 { UInt8(jsRound(Double(x) + (Double(y) - Double(x)) * f)) }
        return RGBA(m(r, other.r), m(g, other.g), m(b, other.b), a)
    }

    func alpha(_ value: Double) -> RGBA { RGBA(r, g, b, UInt8((max(0, min(1, value)) * 255).rounded())) }
}

/// Rounds half up, like JavaScript's Math.round.
@inline(__always) func jsRound(_ x: Double) -> Int { Int((x + 0.5).rounded(.down)) }

/// An RGBA8 buffer in art pixels, premultiplied, with the prototype's drawing primitives.
/// Drawing takes world coordinates; `originX`/`originY` is the world position of pixel (0, 0).
struct PixelCanvas: Equatable, Sendable {
    let width: Int
    let height: Int
    var originX: Int
    var originY: Int
    /// Premultiplied pixels, row by row from the top.
    var pixels: [RGBA]
    /// Drawing outside this world-space box is dropped. Exclusive on the right and bottom.
    var clip: (x0: Int, y0: Int, x1: Int, y1: Int)?

    init(width: Int, height: Int, originX: Int = 0, originY: Int = 0, fill: RGBA = .clear) {
        self.width = max(0, width)
        self.height = max(0, height)
        self.originX = originX
        self.originY = originY
        pixels = Array(repeating: Self.premultiply(fill), count: self.width * self.height)
    }

    static func == (a: PixelCanvas, b: PixelCanvas) -> Bool {
        a.width == b.width && a.height == b.height && a.originX == b.originX && a.originY == b.originY && a.pixels == b.pixels
    }

    @inline(__always) static func premultiply(_ c: RGBA) -> RGBA {
        if c.a == 255 { return c }
        let a = Int(c.a)
        return RGBA(UInt8((Int(c.r) * a + 127) / 255), UInt8((Int(c.g) * a + 127) / 255), UInt8((Int(c.b) * a + 127) / 255), c.a)
    }

    /// The premultiplied pixel at local coordinates.
    func pixel(_ x: Int, _ y: Int) -> RGBA {
        guard x >= 0, y >= 0, x < width, y < height else { return .clear }
        return pixels[y * width + x]
    }

    /// The straight colour at local coordinates, for tests and debugging.
    func colour(_ x: Int, _ y: Int) -> RGBA {
        let p = pixel(x, y)
        guard p.a > 0, p.a < 255 else { return p }
        let a = Int(p.a)
        return RGBA(UInt8(min(255, (Int(p.r) * 255 + a / 2) / a)), UInt8(min(255, (Int(p.g) * 255 + a / 2) / a)),
                    UInt8(min(255, (Int(p.b) * 255 + a / 2) / a)), p.a)
    }

    func isSolid(worldX x: Int, worldY y: Int) -> Bool { pixel(x - originX, y - originY).a >= 128 }

    /// The local pixel box a world rect covers after clipping, or nil when nothing is left.
    @inline(__always) private func bounds(_ x: Int, _ y: Int, _ w: Int, _ h: Int) -> (Int, Int, Int, Int)? {
        guard w > 0, h > 0 else { return nil }
        var x0 = x, y0 = y, x1 = x + w, y1 = y + h
        if let clip {
            x0 = max(x0, clip.x0); y0 = max(y0, clip.y0); x1 = min(x1, clip.x1); y1 = min(y1, clip.y1)
        }
        x0 = max(x0 - originX, 0); y0 = max(y0 - originY, 0)
        x1 = min(x1 - originX, width); y1 = min(y1 - originY, height)
        return x0 < x1 && y0 < y1 ? (x0, y0, x1, y1) : nil
    }

    mutating func rect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ c: RGBA) {
        guard c.a > 0, let (x0, y0, x1, y1) = bounds(x, y, w, h) else { return }
        let width = width
        if c.a == 255 {
            pixels.withUnsafeMutableBufferPointer { px in
                for row in y0..<y1 { for i in (row * width + x0)..<(row * width + x1) { px[i] = c } }
            }
            return
        }
        let s = Self.premultiply(c), k = 255 - Int(c.a)
        pixels.withUnsafeMutableBufferPointer { px in
            for row in y0..<y1 {
                for i in (row * width + x0)..<(row * width + x1) {
                    let d = px[i]
                    px[i] = RGBA(UInt8(Int(s.r) + (Int(d.r) * k + 127) / 255), UInt8(Int(s.g) + (Int(d.g) * k + 127) / 255),
                                 UInt8(Int(s.b) + (Int(d.b) * k + 127) / 255), UInt8(Int(s.a) + (Int(d.a) * k + 127) / 255))
                }
            }
        }
    }

    /// The prototype's `rect` with fractional positions, rounded like canvas `fillRect` after Math.round.
    mutating func rect(_ x: Double, _ y: Double, _ w: Int, _ h: Int, _ c: RGBA) {
        rect(jsRound(x), jsRound(y), w, h, c)
    }

    mutating func disc(_ cx: Double, _ cy: Double, _ r: Int, _ c: RGBA) {
        guard r >= 0 else { return }
        for dy in -r...r {
            let w = Int(Double(r * r - dy * dy).squareRoot())
            rect(cx - Double(w), cy + Double(dy), 2 * w + 1, 1, c)
        }
    }

    mutating func line(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ c: RGBA) {
        let n = max(abs(x1 - x0), abs(y1 - y0)), d = Double(max(n, 1))
        for i in 0...n {
            rect(Double(x0) + Double(x1 - x0) * Double(i) / d, Double(y0) + Double(y1 - y0) * Double(i) / d, 1, 1, c)
        }
    }

    /// Adds light: a radial falloff from `alpha` at the centre to 0 at `r`, composited like canvas "lighter".
    mutating func glow(_ cx: Double, _ cy: Double, _ r: Double, _ c: RGBA, _ alpha: Double) {
        guard r > 0, alpha > 0 else { return }
        let x = Int((cx - r).rounded(.down)), y = Int((cy - r).rounded(.down)), n = Int((2 * r).rounded(.up)) + 1
        guard let (x0, y0, x1, y1) = bounds(x, y, n, n) else { return }
        let width = width, ox = Double(originX), oy = Double(originY)
        pixels.withUnsafeMutableBufferPointer { px in
            for row in y0..<y1 {
                let dy = Double(row) + oy + 0.5 - cy
                for col in x0..<x1 {
                    let dx = Double(col) + ox + 0.5 - cx
                    let d = (dx * dx + dy * dy).squareRoot()
                    guard d < r else { continue }
                    Self.add(&px[row * width + col], c, alpha * (1 - d / r))
                }
            }
        }
    }

    @inline(__always) private static func add(_ d: inout RGBA, _ c: RGBA, _ k: Double) {
        let a = Int((k * 255).rounded())
        guard a > 0 else { return }
        d = RGBA(UInt8(min(255, Int(d.r) + (Int(c.r) * a + 127) / 255)), UInt8(min(255, Int(d.g) + (Int(c.g) * a + 127) / 255)),
                 UInt8(min(255, Int(d.b) + (Int(c.b) * a + 127) / 255)), UInt8(min(255, Int(d.a) + a)))
    }

    /// Adds light to one pixel, like `glow` with a flat alpha.
    mutating func light(_ x: Int, _ y: Int, _ c: RGBA, _ alpha: Double) {
        guard let (x0, y0, _, _) = bounds(x, y, 1, 1) else { return }
        Self.add(&pixels[y0 * width + x0], c, alpha)
    }

    /// Draws `src` over this canvas, matching their world positions.
    mutating func draw(_ src: PixelCanvas) {
        let dx = src.originX - originX, dy = src.originY - originY
        for sy in 0..<src.height {
            let y = sy + dy
            guard y >= 0, y < height else { continue }
            for sx in 0..<src.width {
                let x = sx + dx
                guard x >= 0, x < width else { continue }
                let s = src.pixels[sy * src.width + sx]
                guard s.a > 0 else { continue }
                if s.a == 255 { pixels[y * width + x] = s; continue }
                let d = pixels[y * width + x], k = 255 - Int(s.a)
                pixels[y * width + x] = RGBA(UInt8(Int(s.r) + (Int(d.r) * k + 127) / 255), UInt8(Int(s.g) + (Int(d.g) * k + 127) / 255),
                                             UInt8(Int(s.b) + (Int(d.b) * k + 127) / 255), UInt8(Int(s.a) + (Int(d.a) * k + 127) / 255))
            }
        }
    }

    /// Paints `c` into every empty pixel that touches a solid one on a side, so silhouettes read on any background.
    /// `blocked` (world coordinates) marks pixels that must stay empty, such as ones another layer already covers.
    mutating func outline(_ c: RGBA, blocked: ((Int, Int) -> Bool)? = nil) {
        let w = width, h = height
        var solid = [Bool](repeating: false, count: w * h)
        for i in 0..<pixels.count { solid[i] = pixels[i].a >= 128 }
        let p = Self.premultiply(c)
        for y in 0..<h {
            for x in 0..<w where pixels[y * w + x].a == 0 {
                let touches = (x > 0 && solid[y * w + x - 1]) || (x < w - 1 && solid[y * w + x + 1])
                    || (y > 0 && solid[(y - 1) * w + x]) || (y < h - 1 && solid[(y + 1) * w + x])
                if touches, !(blocked?(x + originX, y + originY) ?? false) { pixels[y * w + x] = p }
            }
        }
    }

    /// A copy of a world-space box of this canvas.
    func crop(x: Int, y: Int, width w: Int, height h: Int) -> PixelCanvas {
        var out = PixelCanvas(width: w, height: h, originX: x, originY: y)
        out.draw(self)
        return out
    }

    /// FNV-1a over the size and pixels, stable across runs, for golden tests.
    var contentHash: UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        @inline(__always) func eat(_ byte: UInt8) { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3 }
        for v in [width, height] { for s in stride(from: 0, to: 32, by: 8) { eat(UInt8(truncatingIfNeeded: v >> s)) } }
        for p in pixels { eat(p.r); eat(p.g); eat(p.b); eat(p.a) }
        return hash
    }

    /// The canvas as an sRGB image, each art pixel `scale` x `scale` device pixels.
    func cgImage(scale: Int = 1) -> CGImage {
        let s = max(1, scale), w = max(1, width * s), h = max(1, height * s)
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        if width > 0, height > 0 {
            bytes.withUnsafeMutableBufferPointer { out in
                for y in 0..<height {
                    for x in 0..<width {
                        let p = pixels[y * width + x]
                        for dy in 0..<s {
                            var i = ((y * s + dy) * w + x * s) * 4
                            for _ in 0..<s {
                                out[i] = p.r; out[i + 1] = p.g; out[i + 2] = p.b; out[i + 3] = p.a
                                i += 4
                            }
                        }
                    }
                }
            }
        }
        let provider = CGDataProvider(data: Data(bytes) as CFData)!
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    }

    func png(scale: Int = 1) -> Data {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return Data() }
        CGImageDestinationAddImage(dest, cgImage(scale: scale), nil)
        CGImageDestinationFinalize(dest)
        return data as Data
    }
}
