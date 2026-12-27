//
//  OpeningBreak.swift
//  Snooker
//
//  The app opens with the icon coming to life: the rack brings six reds to the
//  table and lifts, the cue ball comes straight down and clips the last of them,
//  and the app appears out of the cue ball. The shot is worked out beforehand and handed to Core
//  Animation, so it stays smooth while the app loads behind it.
//

import UIKit

/// Lies over the app's window and takes itself away.
final class OpeningBreakWindow: UIWindow {

    private var onEnd: (() -> Void)?

    init(windowScene: UIWindowScene, onEnd: @escaping () -> Void) {
        self.onEnd = onEnd
        super.init(windowScene: windowScene)
        windowLevel = .normal + 1
        backgroundColor = .clear
        rootViewController = OpeningBreakController { [weak self] in
            self?.isHidden = true
            self?.onEnd?()
            self?.onEnd = nil
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

private final class OpeningBreakController: UIViewController {

    /// Seconds from the first frame.
    private enum Beat {
        static let arrival = 0.6
        static let lift = 0.62
        static let contact = 1.12
        static let reveal = contact + 0.85
        static let end = reveal + 0.45
    }

    private let onEnd: () -> Void
    private let tick = UIImpactFeedbackGenerator(style: .light)
    private var hasStarted = false
    private var isLeaving = false

    init(onEnd: @escaping () -> Void) {
        self.onEnd = onEnd
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        // The same green as the launch screen, so the one becomes the other unseen.
        view.backgroundColor = PlayerStyle.table.uiColor
        view.accessibilityElementsHidden = true
        view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(skip)))
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !hasStarted else { return }
        hasStarted = true
        if UIAccessibility.isReduceMotionEnabled || UIAccessibility.isVoiceOverRunning { leave() } else { play() }
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        // The shot was worked out for the old size.
        leave()
    }

    @objc private func skip() { leave() }

    private func leave() {
        guard !isLeaving else { return }
        isLeaving = true
        UIView.animate(withDuration: 0.22) { self.view.alpha = 0 } completion: { _ in self.onEnd() }
    }

    // MARK: Playing it

    private func play() {
        let shot = BreakShot(table: view.bounds.size)
        let stage = view.layer
        let start = stage.convertTime(CACurrentMediaTime(), from: nil)
        tick.prepare()

        let light = CAGradientLayer()
        light.type = .radial
        light.frame = view.bounds
        light.colors = [UIColor.white.withAlphaComponent(0.13).cgColor, UIColor.clear.cgColor]
        light.startPoint = CGPoint(x: 0.5, y: 0.45)
        light.endPoint = CGPoint(x: 1.25, y: 1)
        stage.addSublayer(light)
        light.add(animation("opacity", from: 0, to: 1, at: start, for: 0.5), forKey: nil)

        // Everything in the rack arrives with it.
        let away = -(view.bounds.midY + 512 * shot.scale)
        let arrival = animation("transform.translation.y", from: away, to: 0, at: start, for: Beat.arrival,
                                timing: CAMediaTimingFunction(controlPoints: 0.16, 0.9, 0.3, 1))

        let red = Self.ball(radius: shot.radius, light: 0xF5444A, base: 0xE0101E, edge: 0xA30A14)
        let white = Self.ball(radius: shot.radius, light: 0xFFFFFF, base: 0xF7F6F0, edge: 0xCFCDC2)
        for index in shot.paths.indices {
            let isCue = index == BreakShot.cue
            let ball = CALayer()
            ball.contents = (isCue ? white : red).cgImage
            ball.contentsScale = view.traitCollection.displayScale
            ball.bounds = CGRect(x: 0, y: 0, width: shot.radius * 2, height: shot.radius * 2)
            ball.shadowPath = CGPath(ellipseIn: ball.bounds, transform: nil)
            ball.shadowOpacity = 0.32
            ball.shadowRadius = shot.radius * 0.22
            ball.shadowOffset = CGSize(width: 0, height: shot.radius * 0.18)
            ball.position = shot.paths[index].last ?? .zero
            stage.addSublayer(ball)

            let roll = CAKeyframeAnimation(keyPath: "position")
            roll.values = shot.paths[index].map { NSValue(cgPoint: $0) }
            roll.beginTime = start + Beat.contact
            roll.duration = BreakShot.duration
            roll.calculationMode = .linear
            roll.fillMode = .both
            roll.isRemovedOnCompletion = false
            ball.add(roll, forKey: "roll")

            if isCue {
                // Straight down from off the table; `roll` holds it at the point of contact until then.
                ball.add(animation("transform.translation.y", from: -shot.approach, to: 0, at: start + Beat.contact - shot.approachTime,
                                   for: shot.approachTime, timing: CAMediaTimingFunction(name: .linear)), forKey: "approach")
            } else {
                ball.add(arrival, forKey: "arrival")
            }
        }

        let rack = CAShapeLayer()
        rack.frame = view.bounds
        rack.path = shot.rack
        rack.fillRule = .evenOdd
        rack.fillColor = UIColor(white: 0.97, alpha: 1).cgColor
        rack.shadowOpacity = 0.28
        rack.shadowRadius = 40 * shot.scale
        rack.shadowOffset = CGSize(width: 0, height: 20 * shot.scale)
        rack.opacity = 0
        stage.addSublayer(rack)
        let lift = start + Beat.lift, ease = CAMediaTimingFunction(name: .easeIn)
        rack.add(arrival, forKey: "arrival")
        rack.add(animation("transform.scale", from: 1, to: 1.4, at: lift, for: 0.34, timing: ease), forKey: "lift")
        rack.add(animation("opacity", from: 1, to: 0, at: lift, for: 0.34, timing: ease), forKey: "fade")
        rack.add(animation("shadowRadius", from: rack.shadowRadius, to: rack.shadowRadius * 3, at: lift, for: 0.34, timing: ease), forKey: "shadow")

        reveal(from: shot.paths[BreakShot.cue][shot.frame(at: Beat.reveal - Beat.contact + 0.08)], at: start + Beat.reveal)

        DispatchQueue.main.asyncAfter(deadline: .now() + Beat.contact) { [weak self] in
            guard let self, !isLeaving else { return }
            tick.impactOccurred(intensity: 0.7)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Beat.end) { [weak self] in
            guard let self, !isLeaving else { return }
            isLeaving = true
            onEnd()
        }
    }

    /// A hole in the table that grows out of the cue ball.
    private func reveal(from centre: CGPoint, at time: CFTimeInterval) {
        let bounds = view.bounds
        func hole(_ radius: CGFloat) -> CGPath {
            let path = CGMutablePath()
            path.addRect(bounds)
            path.addEllipse(in: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2))
            return path
        }
        let reach = hypot(max(centre.x, bounds.width - centre.x), max(centre.y, bounds.height - centre.y))
        let mask = CAShapeLayer()
        mask.frame = bounds
        mask.fillRule = .evenOdd
        mask.path = hole(reach)
        mask.add(animation("path", from: hole(0.1), to: hole(reach), at: time, for: Beat.end - Beat.reveal,
                           timing: CAMediaTimingFunction(controlPoints: 0.6, 0, 0.5, 1)), forKey: "path")
        view.layer.mask = mask
    }

    private func animation(_ key: String, from: Any, to: Any, at time: CFTimeInterval, for duration: CFTimeInterval,
                           timing: CAMediaTimingFunction = CAMediaTimingFunction(name: .easeOut)) -> CABasicAnimation {
        let animation = CABasicAnimation(keyPath: key)
        animation.fromValue = from
        animation.toValue = to
        animation.beginTime = time
        animation.duration = duration
        animation.timingFunction = timing
        animation.fillMode = .both
        animation.isRemovedOnCompletion = false
        return animation
    }

    private static func ball(radius: CGFloat, light: UInt32, base: UInt32, edge: UInt32) -> UIImage {
        let size = CGSize(width: radius * 2, height: radius * 2)
        func color(_ hex: UInt32) -> CGColor {
            CGColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
        return UIGraphicsImageRenderer(size: size).image { context in
            let cg = context.cgContext
            cg.addEllipse(in: CGRect(origin: .zero, size: size))
            cg.clip()
            if let body = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [color(light), color(base), color(edge)] as CFArray, locations: [0, 0.5, 1]) {
                cg.drawRadialGradient(body, startCenter: CGPoint(x: radius * 0.8, y: radius * 0.65), startRadius: 0,
                                      endCenter: CGPoint(x: radius, y: radius), endRadius: radius * 1.12, options: .drawsAfterEndLocation)
            }
            let glint = [UIColor.white.withAlphaComponent(0.75).cgColor, UIColor.white.withAlphaComponent(0).cgColor]
            if let shine = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: glint as CFArray, locations: [0, 1]) {
                let spot = CGPoint(x: radius * 0.68, y: radius * 0.5)
                cg.drawRadialGradient(shine, startCenter: spot, startRadius: 0, endCenter: spot, endRadius: radius * 0.34, options: [])
            }
        }
    }
}

// MARK: - The shot

/// Seven balls on a table the size of the window. The same window always gives the same shot.
private struct BreakShot {

    static let duration = 1.4
    /// The cue ball comes last.
    static let cue = 6
    private static let frameRate = 60.0

    let scale: CGFloat
    let radius: CGFloat
    /// The rack's frame, from the icon.
    let rack: CGPath
    /// Where every ball is from the moment of contact on, frame by frame.
    let paths: [[CGPoint]]
    /// How far the cue ball comes down to the point of contact.
    let approach: CGFloat
    let approachTime: Double

    /// Positions and sizes as in the icon, on its 1024 points.
    private static let reds = [CGPoint(x: 515, y: 289), CGPoint(x: 385.5, y: 511), CGPoint(x: 642.5, y: 511),
                               CGPoint(x: 264, y: 737), CGPoint(x: 515, y: 737), CGPoint(x: 766, y: 737)]
    private static let ballRadius: CGFloat = 107.6
    private static let centre = CGPoint(x: 512, y: 520)

    /// How far off centre the last red is hit, in radii: at 2 the cue ball would miss it.
    private static let offset: CGFloat = 1.7
    /// Reds packed together pass a knock on; how much of the cue ball's speed the nearest gets.
    private static let shove: CGFloat = 0.2
    /// In radii a second.
    private static let speed: CGFloat = 54

    init(table: CGSize) {
        let scale = min(420, min(table.width, table.height) * 0.72) / 1024
        let radius = Self.ballRadius * scale
        self.scale = scale
        self.radius = radius
        let place = CGAffineTransform(translationX: table.width / 2, y: table.height / 2)
            .scaledBy(x: scale, y: scale)
            .translatedBy(x: -Self.centre.x, y: -Self.centre.y)
        rack = Self.rackPath(place)

        var balls = Self.reds.map { (at: $0.applying(place), v: CGVector.zero) }
        // Straight down, past the right side of the last red.
        let target = balls[5].at
        let contact = CGPoint(x: target.x + Self.offset * radius, y: target.y - sqrt(4 - Self.offset * Self.offset) * radius)
        let speed = Self.speed * radius
        for index in 0..<5 {
            let x = balls[index].at.x - contact.x, y = balls[index].at.y - contact.y, distance = hypot(x, y)
            let knock = Self.shove * speed * sqrt(2 * radius / distance) / distance
            balls[index].v = CGVector(dx: x * knock, dy: y * knock)
        }
        balls.append((at: contact, v: CGVector(dx: 0, dy: speed)))
        // From above the table, out of sight.
        approach = contact.y + radius * 2
        approachTime = Double(approach / speed)

        let steps = 16, step = 1 / (Self.frameRate * Double(steps)), drag = CGFloat(exp(-step))
        var paths = balls.map { [$0.at] }
        for _ in 0..<Int(Self.duration * Self.frameRate) {
            for _ in 0..<steps {
                for index in balls.indices { Self.roll(&balls[index], for: step, drag: drag, on: table, radius: radius) }
                for first in balls.indices {
                    for second in 0..<first { Self.collide(&balls, first, second, reach: radius * 2) }
                }
            }
            for index in balls.indices { paths[index].append(balls[index].at) }
        }
        self.paths = paths
    }

    func frame(at time: Double) -> Int { min(paths[0].count - 1, Int(time * Self.frameRate)) }

    private typealias Ball = (at: CGPoint, v: CGVector)

    private static func roll(_ ball: inout Ball, for step: Double, drag: CGFloat, on table: CGSize, radius: CGFloat) {
        ball.at.x += ball.v.dx * step
        ball.at.y += ball.v.dy * step
        ball.v.dx *= drag
        ball.v.dy *= drag
        // The edges of the screen are the cushions.
        if (ball.at.x < radius && ball.v.dx < 0) || (ball.at.x > table.width - radius && ball.v.dx > 0) { ball.v.dx *= -0.75 }
        if (ball.at.y < radius && ball.v.dy < 0) || (ball.at.y > table.height - radius && ball.v.dy > 0) { ball.v.dy *= -0.75 }
    }

    private static func collide(_ balls: inout [Ball], _ first: Int, _ second: Int, reach: CGFloat) {
        let x = balls[second].at.x - balls[first].at.x, y = balls[second].at.y - balls[first].at.y
        let distance = hypot(x, y)
        guard distance < reach, distance > 0 else { return }
        let normal = CGVector(dx: x / distance, dy: y / distance)
        let closing = (balls[first].v.dx - balls[second].v.dx) * normal.dx + (balls[first].v.dy - balls[second].v.dy) * normal.dy
        guard closing > 0 else { return }
        let push = closing * 1.93 / 2
        balls[first].v.dx -= push * normal.dx
        balls[first].v.dy -= push * normal.dy
        balls[second].v.dx += push * normal.dx
        balls[second].v.dy += push * normal.dy
    }

    /// The icon's rounded triangle with room for the balls cut out of it.
    private static func rackPath(_ place: CGAffineTransform) -> CGPath {
        let path = CGMutablePath()
        for room in [149, 116] as [CGFloat] {
            let corners = [reds[0], reds[5], reds[3]]
            let shape = CGMutablePath()
            for index in corners.indices {
                let corner = corners[index], before = corners[(index + 2) % 3], after = corners[(index + 1) % 3]
                // Outwards from the side that ends here, then from the one that begins.
                let from = atan2(corner.y - before.y, corner.x - before.x) - .pi / 2
                let to = atan2(after.y - corner.y, after.x - corner.x) - .pi / 2
                shape.addArc(center: corner, radius: room, startAngle: from, endAngle: to, clockwise: false)
            }
            shape.closeSubpath()
            path.addPath(shape, transform: place)
        }
        return path
    }
}
