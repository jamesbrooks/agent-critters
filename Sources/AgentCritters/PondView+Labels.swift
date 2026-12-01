import AppKit

extension PondView {
    func renderLabels(_ visible: [(crab: Crab, pose: Pose)]) {
        guard !visible.isEmpty else { return }
        let style = settings.labels
        let sorted = visible.sorted { $0.crab.x < $1.crab.x }
        let labels = sorted.map { crab, _ -> (key: String, text: NSAttributedString, size: CGSize) in
            let detail = crab.agent.detail(tokens: settings.labelTokens)
            let key = "\(style)|\(settings.labelFocus)|\(settings.labelMarks)|\(crab.agent.shortTitle)|\(crab.agent.state)|\(detail)|\(crab.agent.activity ?? "")|\(crab.personality.critter.id)"
            if let cached = crab.label, cached.key == key { return cached }
            let text = LabelPainter.text(style, agent: crab.agent, detail: detail, body: crab.body, focus: settings.labelFocus,
                                         marks: settings.labelMarks)
            let size = text.size()
            let box = CGSize(width: ceil(size.width) + style.padding.width, height: ceil(size.height) + style.padding.height)
            crab.label = (key, text, box)
            return (key, text, box)
        }
        let spans = zip(sorted, labels).map { item, label in
            (x: LabelLayout.boxX(centre: item.crab.x + item.crab.width / 2, width: label.size.width, stripWidth: walkWidth), width: label.size.width)
        }
        let tallest = visible.map(\.crab.height).max() ?? 14 * scale
        let base = ground + tallest + (style == .bubble ? 12 : 8)
        let tallestLabel = labels.map(\.size.height).max() ?? 0
        let pitch = LabelLayout.pitch(tallest: tallestLabel, row: labelRow)
        let rows = max(labelLevels, Int((bounds.height - base - tallestLabel) / pitch) + 1)
        let levels = LabelLayout.levels(for: spans, count: rows)
        let pad = LabelPainter.imagePad
        for (k, i) in sorted.indices.sorted(by: { levels[$0] > levels[$1] }).enumerated() {
            let (crab, pose) = sorted[i]
            guard let part = parts[crab.agent.id] else { continue }
            let box = CGRect(x: snap(spans[i].x), y: snap(base + CGFloat(levels[i]) * pitch + pose.labelRise),
                             width: labels[i].size.width, height: labels[i].size.height)
            let anchor = CGPoint(x: crab.x + crab.width / 2, y: ground + pose.rise + crab.height * pose.squashY)
            let tail = style == .bubble ? (LabelLayout.tailX(centre: anchor.x, box: box) - box.minX) : 0
            let imageKey = "\(labels[i].key)|\((tail * 2).rounded())|\(backingScale)"
            if part.labelKey != imageKey {
                part.label.contents = LabelPainter.image(style, text: labels[i].text, size: box.size, tailX: tail,
                                                         body: crab.body, scale: backingScale, state: crab.agent.state)
                part.labelKey = imageKey
            }
            let alpha = pose.motion.labelAlpha * (style.fadesIdle && crab.agent.state == .idle ? 0.55 : 1)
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
