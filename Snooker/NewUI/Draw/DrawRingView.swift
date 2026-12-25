//
//  DrawRingView.swift
//  Snooker
//
//  The draw as a ring. Every won match fills a segment in the winner's
//  colour, so a deep run reads as one coloured path from edge to centre.
//
//  Plain Core Animation layers: the replay is handed to the render server in
//  one go and stays smooth whatever the main thread is doing.
//

import UIKit

final class DrawRingView: UIView {

    /// Called while the finger moves around the ring.
    var onSelect: ((Int) -> Void)?
    /// How many rounds the running replay has shown; nil when it has ended.
    var onReplay: ((Int?) -> Void)?

    private(set) var selected: Int

    private let draw: Draw
    private let track = CAShapeLayer()
    private var segments: [[CAShapeLayer]] = []
    private var faces: [CALayer] = []
    private let hub = CALayer()
    private let centerLabel = UILabel()
    private var laidOutSize = CGSize.zero
    private var portraitTask: Task<Void, Never>?
    private var replayTask: Task<Void, Never>?
    private let haptics = UISelectionFeedbackGenerator()
    private let impact = UIImpactFeedbackGenerator(style: .soft)

    private var count: Int { draw.seats.count }
    private var depth: Int { draw.rounds.count }

    init(draw: Draw, selected: Int, centerText: String?) {
        self.draw = draw
        self.selected = selected
        super.init(frame: .zero)

        layer.addSublayer(track)
        // The final has no segment of its own: it is the centre.
        for round in draw.rounds.dropLast() {
            segments.append(round.nodes.map { _ in
                let segment = CAShapeLayer()
                layer.addSublayer(segment)
                return segment
            })
        }
        for _ in draw.seats {
            let face = CALayer()
            face.masksToBounds = true
            face.contentsGravity = .resizeAspectFill
            layer.addSublayer(face)
            faces.append(face)
        }
        hub.masksToBounds = true
        hub.contentsGravity = .resizeAspectFill
        layer.addSublayer(hub)

        centerLabel.text = draw.champion == nil ? centerText : nil
        centerLabel.numberOfLines = 0
        centerLabel.textAlignment = .center
        centerLabel.adjustsFontSizeToFitWidth = true
        centerLabel.minimumScaleFactor = 0.6
        addSubview(centerLabel)

        // Zero delay: the ring answers on touch-down, and claims the drag
        // before the navigation controller can read it as a swipe back.
        let touch = UILongPressGestureRecognizer(target: self, action: #selector(handleTouch))
        touch.minimumPressDuration = 0
        touch.delegate = self
        addGestureRecognizer(touch)

        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: DrawRingView, _) in
            CATransaction.withoutAnimation { view.applyColors() }
        }

        isAccessibilityElement = true
        accessibilityTraits = .adjustable
        accessibilityLabel = L10n.Draw.ringLabel
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func willMove(toWindow newWindow: UIWindow?) {
        super.willMove(toWindow: newWindow)
        if newWindow == nil { stopReplay() }
    }

    // MARK: Selection

    func select(_ seat: Int) {
        guard seat != selected, draw.seats[seat] != nil else { return }
        let previous = selected
        selected = seat
        applyColors()
        applyFaces()
        bounce(faces[seat], from: 1, to: selectedScale)
        bounce(faces[previous], from: selectedScale, to: 1)
    }

    @objc private func handleTouch(_ gesture: UIGestureRecognizer) {
        switch gesture.state {
        case .began:
            stopReplay()
            haptics.prepare()
            fallthrough
        case .changed:
            guard let seat = seat(at: gesture.location(in: self)), seat != selected, draw.seats[seat] != nil else { return }
            haptics.selectionChanged()
            select(seat)
            onSelect?(seat)
        default:
            break
        }
    }

    private func seat(at point: CGPoint) -> Int? {
        let x = point.x - bounds.midX, y = point.y - bounds.midY
        if hypot(x, y) < centerRadius { return draw.champion }
        let turn = (atan2(y, x) + .pi / 2) / (2 * .pi)
        return Int((turn < 0 ? turn + 1 : turn) * CGFloat(count)) % count
    }

    // MARK: Geometry

    private var side: CGFloat { min(bounds.width, bounds.height) }
    /// Fewer players leave room for bigger faces.
    private var faceSize: CGFloat { side * (count > 16 ? 0.08 : 0.123) }
    private var selectedScale: CGFloat { count > 16 ? 1.4 : 1.2 }
    private var faceRadius: CGFloat { side / 2 - faceSize * selectedScale / 2 - 4 }
    private var outerRadius: CGFloat { faceRadius - faceSize / 2 - 4 }
    private var centerRadius: CGFloat { side * 0.126 }

    private func angle(_ seat: CGFloat) -> CGFloat { seat / CGFloat(count) * 2 * .pi - .pi / 2 }

    private func facePosition(_ seat: Int) -> CGPoint {
        let angle = angle(CGFloat(seat) + 0.5)
        return CGPoint(x: bounds.midX + faceRadius * cos(angle), y: bounds.midY + faceRadius * sin(angle))
    }

    /// `growth` 0 is a hairline on the outside, 1 the full segment. Both have
    /// the same points, so Core Animation can morph one into the other.
    private func segmentPath(level: Int, index: Int, growth: CGFloat = 1) -> CGPath {
        let band = (outerRadius - centerRadius - 6) / CGFloat(depth - 1)
        let outer = outerRadius - CGFloat(level) * band
        let inner = outer - max(0.01, (band - 2.5) * growth)
        let span = CGFloat(2 << level), gap: CGFloat = 1.1
        let from = angle(CGFloat(index) * span), to = angle(CGFloat(index + 1) * span)
        let middle = CGPoint(x: bounds.midX, y: bounds.midY)
        let path = CGMutablePath()
        path.addArc(center: middle, radius: outer, startAngle: from + gap / outer, endAngle: to - gap / outer, clockwise: false)
        path.addArc(center: middle, radius: inner, startAngle: to - gap / inner, endAngle: from + gap / inner, clockwise: true)
        path.closeSubpath()
        return path
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != laidOutSize, side > 0 else { return }
        laidOutSize = bounds.size
        stopReplay()

        CATransaction.withoutAnimation {
            let all = CGMutablePath()
            for (level, round) in segments.enumerated() {
                for (index, segment) in round.enumerated() {
                    let path = segmentPath(level: level, index: index)
                    segment.path = path
                    all.addPath(path)
                }
            }
            track.path = all
            for (seat, face) in faces.enumerated() {
                face.bounds = CGRect(x: 0, y: 0, width: faceSize, height: faceSize)
                face.cornerRadius = faceSize / 2
                face.position = facePosition(seat)
            }
            hub.bounds = CGRect(x: 0, y: 0, width: centerRadius * 2, height: centerRadius * 2)
            hub.cornerRadius = centerRadius
            hub.position = CGPoint(x: bounds.midX, y: bounds.midY)
            centerLabel.font = .systemFont(ofSize: centerRadius * 0.34, weight: .bold)
            centerLabel.frame = CGRect(x: 0, y: 0, width: centerRadius * 1.6, height: centerRadius * 1.6)
            centerLabel.center = hub.position
            applyColors()
            applyFaces()
        }
        loadPortraits()
    }

    // MARK: Appearance

    private func applyColors() {
        let interface = traitCollection.userInterfaceStyle
        track.fillColor = UIColor.secondarySystemFill.resolvedColor(with: traitCollection).cgColor
        for (level, round) in segments.enumerated() {
            for (index, segment) in round.enumerated() {
                let onPath = selected / (2 << level) == index
                if let winner = draw.rounds[level].nodes[index].winner {
                    segment.fillColor = draw.seats[winner]?.style.fill(on: interface).cgColor
                    segment.opacity = winner == selected ? 1 : 0.3
                } else {
                    // Still to play: a hint of the way ahead, while there is one.
                    segment.fillColor = draw.seats[selected]?.style.fill(on: interface).cgColor
                    segment.opacity = onPath && draw.isAlive(selected, before: level) ? 0.4 : 0
                }
            }
        }
        hub.backgroundColor = UIColor.secondarySystemFill.resolvedColor(with: traitCollection).cgColor
        for (seat, face) in faces.enumerated() {
            face.borderColor = draw.seats[seat]?.style.fill(on: interface).cgColor
            face.backgroundColor = draw.seats[seat].map { $0.style.uiColor }?.cgColor
                ?? UIColor.secondarySystemFill.resolvedColor(with: traitCollection).cgColor
        }
    }

    private func applyFaces() {
        for (seat, face) in faces.enumerated() {
            let isSelected = seat == selected
            face.zPosition = isSelected ? 2 : 1
            face.opacity = isSelected ? 1 : 0.85
            face.borderWidth = isSelected ? 2 : 0
            face.transform = isSelected ? CATransform3DMakeScale(selectedScale, selectedScale, 1) : CATransform3DIdentity
        }
        accessibilityValue = draw.seats[selected]?.fullName
    }

    private func bounce(_ face: CALayer, from: CGFloat, to: CGFloat) {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let spring = CASpringAnimation(perceptualDuration: 0.32, bounce: 0.35)
        spring.keyPath = "transform.scale"
        spring.fromValue = from
        spring.toValue = to
        spring.duration = spring.settlingDuration
        face.add(spring, forKey: "transform")
    }

    private func loadPortraits() {
        portraitTask?.cancel()
        let pixels = max(traitCollection.displayScale, 2)
        let small = faceSize * selectedScale * pixels, large = centerRadius * 2 * pixels
        for (seat, player) in draw.seats.enumerated() where faces[seat].contents == nil {
            guard let player else { continue }
            faces[seat].contents = initials(of: player).cgImage
        }
        let champion = draw.champion.flatMap { draw.seats[$0] }
        if let champion, hub.contents == nil {
            hub.contents = initials(of: champion).cgImage
        }
        portraitTask = Task { [weak self, draw] in
            await withTaskGroup(of: Void.self) { group in
                // First in line: the biggest face must not wait for 31 others.
                if let address = champion?.photoURL {
                    group.addTask { [weak self] in
                        guard let image = await PortraitStore.thumbnail(address, side: large), !Task.isCancelled else { return }
                        await self?.showChampion(image)
                    }
                }
                for (seat, player) in draw.seats.enumerated() {
                    guard let address = player?.photoURL else { continue }
                    group.addTask { [weak self] in
                        guard let image = await PortraitStore.thumbnail(address, side: small), !Task.isCancelled else { return }
                        await self?.show(image, seat: seat)
                    }
                }
            }
        }
    }

    private func showChampion(_ image: UIImage) { hub.contents = image.cgImage }

    private func show(_ image: UIImage, seat: Int) { faces[seat].contents = image.cgImage }

    private func initials(of player: StagePlayer) -> UIImage {
        let size = CGSize(width: 96, height: 96)
        return UIGraphicsImageRenderer(size: size).image { context in
            player.style.uiColor.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            let text = NSAttributedString(string: player.initials, attributes: [
                .font: UIFont.systemFont(ofSize: 34, weight: .heavy, width: .expanded),
                .foregroundColor: player.style.uiInk
            ])
            let box = text.size()
            text.draw(at: CGPoint(x: (size.width - box.width) / 2, y: (size.height - box.height) / 2))
        }
    }

    // MARK: Replay

    var canReplay: Bool { draw.champion != nil }

    /// Plays the tournament from the first round: segments pour inwards round
    /// by round, beaten players fade, and the champion rolls to the centre.
    func replay(pace: TimeInterval = 0.6) {
        guard let champion = draw.champion, side > 0 else { return }
        stopReplay()
        select(champion)
        onSelect?(champion)
        guard !UIAccessibility.isReduceMotionEnabled else { return }

        let start = layer.convertTime(CACurrentMediaTime(), from: nil) + 0.25
        let end = start + pace * Double(depth) + 0.5

        for (level, round) in segments.enumerated() {
            for (index, segment) in round.enumerated() {
                let pour = CABasicAnimation(keyPath: "path")
                pour.fromValue = segmentPath(level: level, index: index, growth: 0)
                pour.duration = pace * 0.8
                let brighten = CABasicAnimation(keyPath: "opacity")
                brighten.fromValue = 0
                brighten.toValue = segment.opacity
                brighten.duration = pace * 0.2
                for animation in [pour, brighten] {
                    // A slight sweep around the ring instead of all at once.
                    animation.beginTime = start + pace * (Double(level) + 0.25 * Double(index) / Double(round.count))
                    animation.fillMode = .backwards
                    animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
                    segment.add(animation, forKey: "replay." + (animation.keyPath ?? ""))
                }
            }
        }

        for seat in faces.indices where seat != champion {
            guard let lost = draw.rounds.indices.first(where: { !draw.isAlive(seat, before: $0 + 1) }) else { continue }
            let total = end - start + 0.4
            let out = (pace * (Double(lost) + 0.5)) / total
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [1, 1, 0.2, 0.2, faces[seat].opacity]
            fade.keyTimes = [0, out, out + 0.05, (end - start) / total, 1].map { NSNumber(value: min($0, 1)) }
            fade.beginTime = start
            fade.duration = total
            fade.fillMode = .backwards
            faces[seat].add(fade, forKey: "replay.opacity")
        }

        let roll = CABasicAnimation(keyPath: "position")
        roll.fromValue = facePosition(champion)
        let grow = CABasicAnimation(keyPath: "transform.scale")
        grow.fromValue = faceSize / (centerRadius * 2)
        let appear = CABasicAnimation(keyPath: "opacity")
        appear.fromValue = 0
        appear.duration = 0.05
        for animation in [roll, grow] {
            animation.duration = 0.55
            animation.timingFunction = CAMediaTimingFunction(controlPoints: 0.3, 0, 0.1, 1)
        }
        for animation in [roll, grow, appear] {
            animation.beginTime = start + pace * Double(depth - 1)
            animation.fillMode = .backwards
            hub.add(animation, forKey: "replay." + (animation.keyPath ?? ""))
        }

        onReplay?(0)
        replayTask = Task { [weak self, depth, impact] in
            impact.prepare()
            try? await Task.sleep(for: .seconds(0.25))
            for level in 0..<depth {
                try? await Task.sleep(for: .seconds(pace))
                guard !Task.isCancelled else { return }
                impact.impactOccurred(intensity: 0.4 + 0.6 * Double(level + 1) / Double(depth))
                self?.onReplay?(level + 1)
            }
            self?.replayTask = nil
            self?.onReplay?(nil)
        }
    }

    func stopReplay() {
        guard let task = replayTask else { return }
        task.cancel()
        replayTask = nil
        for layer in segments.joined().map({ $0 as CALayer }) + faces + [hub] {
            for key in layer.animationKeys() ?? [] where key.hasPrefix("replay.") { layer.removeAnimation(forKey: key) }
        }
        onReplay?(nil)
    }

    // MARK: Accessibility

    override func accessibilityIncrement() { step(1) }
    override func accessibilityDecrement() { step(-1) }

    private func step(_ direction: Int) {
        var seat = selected
        repeat { seat = (seat + direction + count) % count } while draw.seats[seat] == nil && seat != selected
        select(seat)
        onSelect?(seat)
    }
}

extension DrawRingView: UIGestureRecognizerDelegate {
    /// The corners outside the ring stay free for the system's own gestures.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        let point = touch.location(in: self)
        return hypot(point.x - bounds.midX, point.y - bounds.midY) <= side / 2 + 8
    }
}

private extension CATransaction {
    static func withoutAnimation(_ changes: () -> Void) {
        begin()
        setDisableActions(true)
        changes()
        commit()
    }
}
