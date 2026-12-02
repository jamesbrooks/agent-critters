import AppKit

extension PondView {
    func renderLabels(_ visible: [(avatar: Avatar, pose: Pose)]) {
        guard !visible.isEmpty else { return }
        let style = settings.labels
        let sorted = visible.sorted { $0.avatar.x < $1.avatar.x }
        let labels = sorted.map { avatar, _ -> (key: String, text: NSAttributedString, size: CGSize) in
            let detail = avatar.agent.detail(tokens: settings.labelTokens)
            let key = "\(style)|\(settings.labelFocus)|\(settings.labelMarks)|\(avatar.agent.shortTitle)|\(avatar.agent.state)|\(detail)|\(avatar.agent.activity ?? "")|\(avatar.personality.critter.id)"
            if let cached = avatar.label, cached.key == key { return cached }
            let text = LabelPainter.text(style, agent: avatar.agent, detail: detail, body: avatar.body, focus: settings.labelFocus,
                                         marks: settings.labelMarks)
            let size = text.size()
            let box = CGSize(width: ceil(size.width) + style.padding.width, height: ceil(size.height) + style.padding.height)
            avatar.label = (key, text, box)
            return (key, text, box)
        }
        let spans = zip(sorted, labels).map { item, label in
            (x: LabelLayout.boxX(centre: item.avatar.x + item.avatar.width / 2, width: label.size.width, stripWidth: walkWidth), width: label.size.width)
        }
        let tallest = visible.map(\.avatar.height).max() ?? 14 * scale
        let base = ground + tallest + (style == .bubble ? 12 : 8) + (settings.mode == .village ? villageDot * 12 : 0)
        let tallestLabel = labels.map(\.size.height).max() ?? 0
        let pitch = LabelLayout.pitch(tallest: tallestLabel, row: labelRow)
        let rows = max(labelLevels, Int((bounds.height - base - tallestLabel) / pitch) + 1)
        let levels = LabelLayout.levels(for: spans, count: rows)
        let pad = LabelPainter.imagePad
        for (k, i) in sorted.indices.sorted(by: { levels[$0] > levels[$1] }).enumerated() {
            let (avatar, pose) = sorted[i]
            guard let part = parts[avatar.agent.id] else { continue }
            let box = CGRect(x: snap(spans[i].x), y: snap(base + CGFloat(levels[i]) * pitch + pose.labelRise),
                             width: labels[i].size.width, height: labels[i].size.height)
            let anchor = CGPoint(x: avatar.x + avatar.width / 2, y: ground + pose.rise + avatar.height * pose.squashY)
            let tail = style == .bubble ? (LabelLayout.tailX(centre: anchor.x, box: box) - box.minX) : 0
            let imageKey = "\(labels[i].key)|\((tail * 2).rounded())|\(backingScale)"
            if part.labelKey != imageKey {
                part.label.contents = LabelPainter.image(style, text: labels[i].text, size: box.size, tailX: tail,
                                                         body: avatar.body, scale: backingScale, state: avatar.agent.state)
                part.labelKey = imageKey
            }
            let alpha = pose.motion.labelAlpha * (style.fadesIdle && avatar.agent.state == .idle ? 0.55 : 1)
            part.set(part.label, hidden: false)
            part.set(part.label, frame: box.insetBy(dx: -pad, dy: -pad), slot: 2)
            part.set(part.label, opacity: alpha, slot: 2)
            part.label.zPosition = CGFloat(2 * k + 1)
            if let line = LabelPainter.line(style, box: box, level: levels[i], anchor: anchor) {
                if part.line.isHidden || part.lineSpec != line {
                    let path = CGMutablePath()
                    path.move(to: line.from)
                    path.addLine(to: line.to)
                    part.line.path = path
                    part.line.lineWidth = line.width
                    part.line.strokeColor = NSColor(hex: line.color).withAlphaComponent(line.alpha).cgColor
                    part.lineSpec = line
                }
                part.set(part.line, hidden: false)
                part.set(part.line, opacity: alpha, slot: 3)
                part.line.zPosition = CGFloat(2 * k)
            } else {
                part.set(part.line, hidden: true)
            }
        }
    }
}
