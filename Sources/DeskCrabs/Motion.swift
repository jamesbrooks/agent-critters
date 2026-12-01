import CoreGraphics

/// The arrive and leave animations, as plain functions of time so they can be tested.
enum Motion {
    static let fall = 0.45
    static let squash = 0.1
    static let bounce = 0.25
    static let labelFade = 0.3
    static let dropTotal = fall + squash + bounce + labelFade
    static let dig = 1.4
    static let dropHeight: CGFloat = 2.5
    static let fade = 0.5

    struct Frame: Equatable {
        var lift: CGFloat = 0
        var sink: CGFloat = 0
        var squashX: CGFloat = 1
        var squashY: CGFloat = 1
        var clawsUp = false
        var labelAlpha: CGFloat = 1
        var alpha: CGFloat = 1
    }

    /// Falls from `dropHeight` times its own height, squashes on landing, hops once, then shows its label.
    static func drop(at t: Double, height: CGFloat) -> Frame {
        var f = Frame(labelAlpha: 0)
        if t < fall {
            let k = CGFloat(max(t, 0) / fall)
            f.lift = height * dropHeight * (1 - k * k)
            f.clawsUp = true
        } else if t < fall + squash {
            let k = CGFloat((t - fall) / squash)
            f.squashY = 0.72 + 0.28 * k
            f.squashX = 1.22 - 0.22 * k
        } else if t < fall + squash + bounce {
            let k = CGFloat((t - fall - squash) / bounce)
            f.lift = sin(.pi * k) * height * 0.22
            f.clawsUp = true
        } else {
            f.labelAlpha = min(1, CGFloat((t - fall - squash - bounce) / labelFade))
        }
        return f
    }

    /// Hides its label, then sinks below the ground, slowly at first.
    static func dig(at t: Double, height: CGFloat) -> Frame {
        let k = CGFloat(min(max(t, 0) / dig, 1))
        return Frame(
            sink: pow(k, 1.4) * (height + 6),
            labelAlpha: max(0, 1 - CGFloat(max(t, 0) / 0.2))
        )
    }

    /// The plain arrival used when drop-ins are switched off.
    static func fadeIn(at t: Double) -> Frame {
        let k = CGFloat(min(max(t, 0) / fade, 1))
        return Frame(labelAlpha: k, alpha: k)
    }

    static func fadeOut(at t: Double) -> Frame {
        let k = CGFloat(1 - min(max(t, 0) / fade, 1))
        return Frame(labelAlpha: k, alpha: k)
    }
}
