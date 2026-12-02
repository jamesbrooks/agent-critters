import AppKit

extension PondView {
    /// The village world's left edge on this strip. The widened world fills the strip, so this is 0 or the part of a
    /// village pixel left over, keeping the shore on the strip's right edge.
    func villageOrigin(_ village: Village) -> CGFloat {
        snap(max(walkWidth - CGFloat(village.width) * villageDot, 0))
    }

    /// A village x position, in art pixels, as a point on the strip.
    func stripX(_ art: Int, in village: Village) -> CGFloat {
        villageOrigin(village) + CGFloat(art) * villageDot
    }

    /// Points each resting critter of a clan with a lit fire at its seat; everyone else wanders as usual.
    func seat(now: Double = CACurrentMediaTime()) {
        guard settings.mode == .village, let village else {
            for avatar in avatars.values { avatar.target = nil }
            return
        }
        guard now - seatedAt >= 0.5 else { return }
        seatedAt = now
        let seats = Campfire.seats(avatars.values.filter { $0.stage == .walking }.map(\.agent))
        for avatar in avatars.values {
            guard let seat = seats[avatar.agent.id], let clan = avatar.agent.signals?.clan,
                  let district = village.districts.first(where: { $0.clan == clan })
            else {
                avatar.target = nil
                continue
            }
            let fire = stripX(district.fireX, in: village)
            let spot = fire + CGFloat(Campfire.spots[seat]) * villageDot
            avatar.facing = spot < fire ? 1 : -1
            let gap = avatar.width / 2 + 2 * villageDot
            let centre = avatar.facing > 0 ? min(spot, fire - gap) : max(spot, fire + gap)
            avatar.target = min(max(centre - avatar.width / 2, 0), max(walkWidth - avatar.width, 0))
        }
    }

    /// Walks a critter towards its seat; true when it has one, so it doesn't wander this frame.
    func walkToSeat(_ avatar: Avatar, dt: Double) -> Bool {
        guard let target = avatar.target, avatar.stage == .walking, avatar.act == nil else {
            avatar.travelling = false
            avatar.seated = false
            return false
        }
        let d = target - avatar.x
        avatar.travelling = abs(d) > 1
        avatar.seated = !avatar.travelling
        if avatar.travelling {
            avatar.dir = d > 0 ? 1 : -1
            avatar.x += avatar.dir * min(abs(d), 70 * avatar.pace * CGFloat(dt))
        } else {
            avatar.x = target
            avatar.dir = avatar.facing
        }
        return true
    }

    func renderStick(_ avatar: Avatar, pose: Pose, _ part: Parts) {
        guard avatar.seated else {
            part.set(part.stick, hidden: true)
            return
        }
        let since = avatar.agent.signals?.blockedSince ?? avatar.stateSince
        let minutes = Date().timeIntervalSince(since) / 60
        let left = avatar.facing < 0
        let flame = Int(avatar.clock * 6) % 2
        let key = "\(Campfire.toast(minutes: minutes))|\(Campfire.onFire(minutes: minutes) ? flame : -1)|\(left)"
        if part.stickKey != key {
            part.stick.contents = Campfire.stick(minutes: minutes, flame: flame, left: left)
            part.stickKey = key
        }
        let px = avatar.dot
        let size = CGSize(width: 6 * px, height: 8 * px)
        let x = left ? avatar.x + pose.dx - size.width + px : avatar.x + pose.dx + avatar.width - px
        part.set(part.stick, hidden: false)
        part.set(part.stick, frame: CGRect(x: snap(x), y: snap(ground + pose.rise + avatar.height * 0.3), width: size.width, height: size.height), slot: 5)
    }
}

/// One animated piece of the village's back row: prerendered frames at a fixed spot on the strip.
struct BackRowPart {
    var frames: [CGImage]
    var rect: CGRect
    var fps: Double
    var active: Bool

    func frame(at clock: Double) -> Int {
        active && frames.count > 1 ? Int(clock * fps) % frames.count : 0
    }
}

extension PondView {
    /// Shows the village's static image and its few animated parts behind the critters, or clears them for nil.
    func setBackRow(_ image: CGImage?, frame: CGRect, parts: [BackRowPart]) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        backRowParts = []
        backRow.sublayers?.forEach { $0.removeFromSuperlayer() }
        guard let image else {
            backRow.isHidden = true
            return
        }
        backRow.isHidden = false
        let picture = CALayer()
        picture.delegate = Quiet.shared
        picture.magnificationFilter = .nearest
        picture.contents = image
        picture.frame = frame
        backRow.addSublayer(picture)
        let clock = CACurrentMediaTime()
        for part in parts where !part.frames.isEmpty {
            let layer = CALayer()
            layer.delegate = Quiet.shared
            layer.magnificationFilter = .nearest
            layer.frame = part.rect
            let i = part.frame(at: clock)
            layer.contents = part.frames[i]
            backRow.addSublayer(layer)
            backRowParts.append((part, layer, i))
        }
    }

    /// Steps the animated parts inside the existing tick; a part only changes when its frame does.
    func animateBackRow() {
        guard !backRowParts.isEmpty else { return }
        let clock = CACurrentMediaTime()
        for i in backRowParts.indices {
            let entry = backRowParts[i]
            let next = entry.part.frame(at: clock)
            guard next != entry.frame else { continue }
            entry.layer.contents = entry.part.frames[next]
            backRowParts[i].frame = next
        }
    }

    /// Where the back row's art goes on this strip: the world placed like `villageOrigin`, its ground row on the strip's ground.
    func backRowFrame(_ village: Village, artHeight: Int, artGround: Int) -> CGRect {
        let dot = villageDot
        let below = CGFloat(artHeight - artGround) * dot
        return CGRect(x: villageOrigin(village), y: ground - below, width: CGFloat(village.width) * dot, height: CGFloat(artHeight) * dot)
    }
}

extension PondView {
    /// Shows the renderer's strip art as the back row.
    func showStripArt(_ art: StripArt, village: Village) {
        let frame = backRowFrame(village, artHeight: art.image.height, artGround: art.ground)
        let dot = villageDot
        let parts = art.parts.map { part in
            let w = CGFloat(part.frames[0].width) * dot, h = CGFloat(part.frames[0].height) * dot
            return BackRowPart(frames: part.frames.map { $0.cgImage() },
                               rect: CGRect(x: frame.minX + CGFloat(part.x) * dot, y: frame.maxY - CGFloat(part.y) * dot - h, width: w, height: h),
                               fps: part.fps, active: part.active)
        }
        setBackRow(art.image.cgImage(), frame: frame, parts: parts)
        if parts.contains(where: \.active) { start() }
    }

    /// A puff where a catch-up reveal just showed something.
    func revealPuff(atArt x: Int, in village: Village) {
        puff(at: stripX(x, in: village), count: 8, sand: false, size: villageDot)
        start()
    }
}

extension PondView {
    /// Another display's share of the village: its outskirts at the edge nearest home.
    func showOutskirts(_ village: Village, homeIsLeft: Bool) {
        let now = Date()
        let hour = VillageController.hour(now)
        let art = VillageArt.outskirts(village: village, homeIsLeft: homeIsLeft, hour: hour, season: Season.current(date: now),
                                       width: villageWidth)
        let key = art.contentHash | 1
        guard key != backRowKey else { return }
        backRowKey = key
        let dot = villageDot
        let width = CGFloat(art.width) * dot
        let below = CGFloat(art.height - VillageArt.stripGround) * dot
        let frame = CGRect(x: homeIsLeft ? 0 : max(walkWidth - width, 0), y: ground - below, width: width, height: CGFloat(art.height) * dot)
        setBackRow(art.cgImage(), frame: frame, parts: [])
    }
}
