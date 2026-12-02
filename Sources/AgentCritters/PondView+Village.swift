import AppKit

extension PondView {
    /// The village world's left edge on this strip: centred at 45% of the walkable width, kept on the strip.
    func villageOrigin(_ village: Village) -> CGFloat {
        let width = CGFloat(village.width) * villageDot
        return snap(min(max(walkWidth * 0.45 - width / 2, 0), max(walkWidth - width, 0)))
    }

    /// A village x position, in art pixels, as a point on the strip.
    func stripX(_ art: Int, in village: Village) -> CGFloat {
        villageOrigin(village) + CGFloat(art) * villageDot
    }

    /// Points each resting critter of a clan with a lit fire at its seat; everyone else wanders as usual.
    func seat() {
        guard settings.mode == .village, let village else {
            for avatar in avatars.values { avatar.target = nil }
            return
        }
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
        part.stick.frame = CGRect(x: snap(x), y: snap(ground + pose.rise + avatar.height * 0.3), width: size.width, height: size.height)
    }
}
