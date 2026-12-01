import CoreGraphics

enum SizeMode: String { case context, random, fixed }

/// How big each critter's pixels are, from the strip's scale and the size setting.
enum Sizing {
    static let squash = 0.25

    static func factor(_ mode: SizeMode, tokens: Int?, sizeTokens: Int, random: Double) -> Double {
        switch mode {
        case .fixed: return 1
        case .random: return 1 + random
        case .context:
            guard let tokens, sizeTokens > 0 else { return 1 }
            return 1 + min(Double(max(tokens, 0)) / Double(sizeTokens), 1)
        }
    }

    /// Rounded to half a point, so every pixel covers whole Retina pixels.
    static func pixelSize(scale: CGFloat, _ mode: SizeMode, tokens: Int?, sizeTokens: Int, random: Double) -> CGFloat {
        (scale * factor(mode, tokens: tokens, sizeTokens: sizeTokens, random: random) * 2).rounded() / 2
    }

    /// A big critter's pixel size, rounded down to whole screen pixels so it stays sharp.
    static func dot(px: CGFloat, density: Double, backing: CGFloat) -> CGFloat {
        guard density > 1 else { return px }
        return max(1, (px * backing / CGFloat(density)).rounded(.down)) / backing
    }

    /// Width and height stretch while it changes size, easing back over `squash` seconds.
    static func squash(remaining: Double) -> (x: CGFloat, y: CGFloat) {
        let k = CGFloat(min(max(remaining / squash, 0), 1))
        return (1 + 0.12 * k, 1 - 0.18 * k)
    }

    static func tokenText(_ n: Int) -> String {
        let k = Int((Double(n) / 1000).rounded())
        if k >= 1000 { return String(format: "%.1fM", Double(n) / 1_000_000) }
        return n >= 1000 ? "\(k)k" : "\(max(n, 0))"
    }
}
