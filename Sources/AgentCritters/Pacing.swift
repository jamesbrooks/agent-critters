import Foundation

/// When the strip next needs a frame: every frame while anything moves, a slow beat while only the update frog floats, else only when a dozer's zzz changes.
enum Pacing {
    static let zzzBeat = 0.8
    static let floatBeat = 1.0 / 12

    /// Seconds to the next tick, or nil when there's nothing left to draw; `frame` is one frame's length.
    static func delay(moving: Bool, dozing clocks: [Double], floating: Bool = false, frame: Double) -> Double? {
        if moving { return frame }
        let zzz = clocks.map { zzzBeat - $0.truncatingRemainder(dividingBy: zzzBeat) }.min().map { min(max($0, frame), zzzBeat) }
        let float = floating ? max(floatBeat, frame) : nil
        return [zzz, float].compactMap { $0 }.min()
    }

    /// The longest step the simulation takes in one tick, so a stall doesn't make critters jump.
    static func maxStep(after delay: Double) -> Double {
        max(0.1, delay + 0.1)
    }
}
