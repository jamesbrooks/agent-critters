import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A week of village days as one looping GIF: a date card, then the village every hour from 08:00 to 19:00.
enum WeekReel {
    static let hours = Array(8...19)
    static let fps = 8.0

    /// The frames for each day, in order, laid out at the strip's `width`. Each day is folded with the totals of the days before it.
    static func frames(_ days: [DayFile], lifetime start: Lifetime = Lifetime(), width: Int = VillageLayout.width, season: (DayFile) -> Season) -> [PixelCanvas] {
        var life = start
        var out: [PixelCanvas] = []
        for day in days.sorted(by: { $0.day < $1.day }) {
            let whole = VillageSim.fold(day: day, lifetime: life)
            out.append(card(day.day, width: max(whole.width, width)))
            for hour in hours {
                let village = VillageSim.fold(day: day, lifetime: life, through: hour * 60 - 15).widened(to: width)
                out.append(VillageArt.scene(village: village, hour: Double(hour) + 0.5, season: season(day)))
            }
            life = life.adding(day, village: whole)
        }
        return out
    }

    static func card(_ day: String, width: Int) -> PixelCanvas {
        var c = PixelCanvas(width: width, height: VillageArt.sceneHeight, fill: RGBA(hex: 0x141833))
        let text = VillageArt.dateLabel(day) ?? day
        PixelFont.draw(text, into: &c, x: (width - PixelFont.width(text)) / 2, y: VillageArt.sceneHeight / 2 - 3, colour: RGBA(hex: 0xF4ECD8))
        return c
    }

    static func gif(_ frames: [PixelCanvas], scale: Int = 2) -> Data? {
        let data = NSMutableData()
        guard !frames.isEmpty,
              let dest = CGImageDestinationCreateWithData(data, UTType.gif.identifier as CFString, frames.count, nil)
        else { return nil }
        CGImageDestinationSetProperties(dest, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        for (i, frame) in frames.enumerated() {
            let delay = i % (hours.count + 1) == 0 ? 0.6 : 1 / fps
            CGImageDestinationAddImage(dest, frame.cgImage(scale: scale),
                                       [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay]] as CFDictionary)
        }
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }
}
