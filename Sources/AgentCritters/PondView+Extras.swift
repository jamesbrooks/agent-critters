import AppKit

extension PondView {
    /// The village's pixel: the critters' own pixel, rounded to whole screen pixels.
    var villageDot: CGFloat { Self.villageDot(scale: scale, backing: backingScale, points: walkWidth) }

    /// One screen pixel smaller at a time until the whole village fits in `points`, so a narrow display keeps its shore.
    nonisolated static func villageDot(scale: CGFloat, backing: CGFloat, points: CGFloat = .infinity) -> CGFloat {
        var dot = max(1, (scale * backing).rounded())
        while dot > 1, points * backing / dot < CGFloat(VillageLayout.width) { dot -= 1 }
        return dot / backing
    }

    /// A strip's village width in village pixels, from its width in points.
    nonisolated static func villageWidth(points: CGFloat, scale: CGFloat, backing: CGFloat) -> Int {
        max(Int(points / villageDot(scale: scale, backing: backing, points: points)), VillageLayout.width)
    }

    /// Half the critter pixel, for the weather over a critter's head.
    var propDot: CGFloat {
        max(1, (scale / 2 * backingScale).rounded()) / backingScale
    }

    /// How wide this strip's village world is, in village pixels.
    var villageWidth: Int {
        Self.villageWidth(points: walkWidth, scale: scale, backing: backingScale)
    }

    func renderExtras(_ avatar: Avatar, pose: Pose, _ part: Parts) {
        guard settings.mode == .village, avatar.stage == .walking, avatar.stageTime >= 0, !pose.hidden else {
            part.hideExtras()
            part.duckCount = 0
            return
        }
        renderWeather(avatar, pose: pose, part)
        renderDucklings(avatar, pose: pose, part)
        renderStick(avatar, pose: pose, part)
    }

    private func renderWeather(_ avatar: Avatar, pose: Pose, _ part: Parts) {
        guard avatar.agent.signals?.testsFailing == true || avatar.agent.signals?.lastPassAt != nil,
              let weather = Extras.weather(avatar.agent.signals, now: Date()) else {
            part.set(part.weather, hidden: true)
            return
        }
        let px = propDot
        let centre = avatar.x + pose.dx + avatar.width / 2
        let head = ground + pose.rise + avatar.height * pose.squashY
        let image: CGImage
        let key: String
        var origin: CGPoint
        var opacity: CGFloat = 1
        switch weather {
        case .rain:
            let frame = Int(avatar.clock * 8.8) % 4
            key = "rain\(frame)"
            image = Extras.cloud(frame: frame)
            origin = CGPoint(x: centre - 6.5 * px, y: head - 6 * px)
        case .sun:
            let frame = Int(avatar.clock * 4) % 2
            key = "sun\(frame)"
            image = Extras.sun(frame: frame)
            origin = CGPoint(x: centre + avatar.width / 4, y: head + 2 * px)
        case .rainbow(let fade):
            key = "rainbow"
            image = Extras.rainbow()
            origin = CGPoint(x: centre - 11.5 * px, y: head + px)
            opacity = CGFloat(fade)
        }
        if part.weatherKey != key {
            part.weather.contents = image
            part.weatherKey = key
        }
        let size = CGSize(width: CGFloat(image.width) * px, height: CGFloat(image.height) * px)
        part.set(part.weather, hidden: false)
        part.set(part.weather, frame: CGRect(origin: CGPoint(x: snap(origin.x), y: snap(origin.y)), size: size), slot: 4)
        part.set(part.weather, opacity: opacity, slot: 4)
    }

    private func renderDucklings(_ avatar: Avatar, pose: Pose, _ part: Parts) {
        let count = settings.villageExtras ? Extras.ducklings(avatar.agent.signals) : 0
        guard count > 0 || part.duckCount > 0 else { return }
        let px = Sizing.dot(px: avatar.px, density: 1.5, backing: backingScale)
        let walking = avatar.speed > 0
        for (i, layer) in part.ducks.enumerated() {
            let x = avatar.x + pose.dx + Extras.ducklingX(i, parentWidth: avatar.width, dir: avatar.dir, px: px)
            guard i < count else {
                if i < part.duckCount { puff(at: x + 3 * px, count: 4, sand: true, size: px) }
                part.set(layer, hidden: true)
                continue
            }
            if i >= part.duckCount { puff(at: x + 3 * px, count: 3, sand: false, size: px) }
            let frame = walking ? (Int(avatar.clock / 0.14) + i) % 2 : 0
            let key = frame &+ 2 &* avatar.personality.critter.id.hashValue
            if part.duckKeys[i] != key {
                layer.contents = Extras.duckling(color: avatar.body, frame: frame)
                part.duckKeys[i] = key
            }
            let lift = walking ? abs(sin(avatar.clock * 9 + Double(i))) * px : 0
            part.set(layer, hidden: false)
            part.set(layer, frame: CGRect(x: snap(x), y: snap(ground + lift), width: 6 * px, height: 4 * px), slot: 6 + i)
        }
        part.duckCount = count
    }
}
