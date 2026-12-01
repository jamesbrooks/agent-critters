import CoreGraphics

enum Pace {
    /// Walking speed multiplier: `scale` keeps the default critter's pace the same at any pixel size, and with `sizeSpeed` bigger critters walk slower.
    static func factor(px: CGFloat, scale: CGFloat, speed: CGFloat, sizeSpeed: Bool) -> CGFloat {
        let base = scale / 3
        let bySize = sizeSpeed && px > 0 ? scale / px : 1
        return base * bySize * speed
    }
}
