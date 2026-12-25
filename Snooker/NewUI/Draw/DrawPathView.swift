//
//  DrawPathView.swift
//  Snooker
//
//  The selected player's way through the draw, on their own colour: one ball
//  per round with the opponent and score, or everyone who may still be waiting.
//

import UIKit

final class DrawPathView: UIView {

    var onPlayer: (() -> Void)?
    var onMatch: ((MatchDTO) -> Void)?

    private let nameButton = UIButton(type: .system)
    private let outcomeLabel = UILabel()
    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private var steps: [DrawStepView] = []
    /// Rounds before the ring starts; the replay leaves these visible.
    private var leading = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        // The path must fit beside the ring, so very large text stops growing here.
        maximumContentSizeCategory = .accessibilityMedium

        nameButton.contentHorizontalAlignment = .leading
        nameButton.titleLabel?.adjustsFontSizeToFitWidth = true
        nameButton.titleLabel?.minimumScaleFactor = 0.5
        nameButton.addAction(UIAction { [weak self] _ in self?.onPlayer?() }, for: .primaryActionTriggered)

        outcomeLabel.font = UIFontMetrics(forTextStyle: .body).scaledFont(for: .systemFont(ofSize: 17, weight: .semibold))
        outcomeLabel.adjustsFontForContentSizeCategory = true
        outcomeLabel.adjustsFontSizeToFitWidth = true
        outcomeLabel.minimumScaleFactor = 0.7

        stack.alignment = .top
        stack.distribution = .fillEqually
        stack.spacing = 2
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.addSubview(stack)

        for view in [nameButton, outcomeLabel, scrollView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        stack.translatesAutoresizingMaskIntoConstraints = false

        top = nameButton.topAnchor.constraint(equalTo: topAnchor, constant: 14)
        let content = scrollView.contentLayoutGuide, frame = scrollView.frameLayoutGuide
        NSLayoutConstraint.activate([
            top,
            nameButton.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            nameButton.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -20),
            nameButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
            outcomeLabel.topAnchor.constraint(equalTo: nameButton.bottomAnchor),
            outcomeLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            outcomeLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            scrollView.topAnchor.constraint(equalTo: outcomeLabel.bottomAnchor, constant: 16),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -14),
            stack.heightAnchor.constraint(equalTo: frame.heightAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func show(_ player: StagePlayer, outcome: String, steps newSteps: [Draw.Step], leading: Int, columns: Int, animated: Bool) {
        self.leading = leading
        let ink = player.style.uiInk

        var configuration = UIButton.Configuration.plain()
        configuration.contentInsets = .zero
        configuration.attributedTitle = AttributedString(player.familyName, attributes: AttributeContainer([
            .font: UIFont.stage(34, relativeTo: .title1)
        ]))
        configuration.titleLineBreakMode = .byTruncatingTail
        configuration.image = UIImage(systemName: "chevron.right", withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .bold))
        configuration.imagePlacement = .trailing
        configuration.imagePadding = 8
        configuration.baseForegroundColor = ink
        nameButton.configuration = configuration
        nameButton.accessibilityLabel = player.fullName

        outcomeLabel.text = outcome
        outcomeLabel.textColor = ink

        // Views are reused: dragging around the ring changes them many times a second.
        // Short paths keep the column width of a full one, so nothing jumps.
        let visible = max(newSteps.count, columns)
        while steps.count < visible {
            let view = DrawStepView()
            view.onTap = { [weak self] in self?.onMatch?($0) }
            steps.append(view)
            stack.addArrangedSubview(view)
        }
        for (index, view) in steps.enumerated() {
            view.isHidden = index >= visible
            view.alpha = 1
            view.show(newSteps.indices.contains(index) ? newSteps[index] : nil, ink: ink)
        }
        columnCount = visible
        setNeedsLayout()

        UIView.animate(withDuration: animated ? 0.25 : 0, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
            self.backgroundColor = player.style.uiColor
        }
        layoutIfNeeded()
        let end = max(0, scrollView.contentSize.width - scrollView.bounds.width)
        scrollView.contentOffset.x = min(end, CGFloat(max(0, newSteps.count - columns)) * (columnWidth + stack.spacing))
    }

    /// During the replay, matches appear as their round is played.
    func reveal(rounds: Int?) {
        UIView.animate(withDuration: rounds == 0 ? 0 : 0.25) {
            for (index, view) in self.steps.enumerated() {
                view.alpha = rounds.map { index < self.leading + $0 } ?? true ? 1 : 0
            }
        }
    }

    /// Extra room above the name when the panel reaches under the navigation bar.
    var topInset: CGFloat = 0 { didSet { top.constant = 14 + topInset } }

    /// Height without the safe area below, the same for every player.
    func fittingHeight(width: CGFloat) -> CGFloat {
        let text = nameButton.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).height
        let row = steps.map { $0.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).height }.max() ?? 0
        return 14 + max(44, text) + outcomeLabel.intrinsicContentSize.height + 16 + row + 12
    }

    private var top: NSLayoutConstraint!
    private var columnCount = 1
    private lazy var widthConstraint = stack.widthAnchor.constraint(equalToConstant: 0)
    private var columnWidth: CGFloat {
        let available = bounds.width - 28 - stack.spacing * CGFloat(columnCount - 1)
        return max(68, available / CGFloat(columnCount))
    }

    override func layoutSubviews() {
        let width = columnWidth * CGFloat(columnCount) + stack.spacing * CGFloat(columnCount - 1)
        if widthConstraint.constant != width { widthConstraint.constant = width }
        widthConstraint.isActive = bounds.width > 0
        super.layoutSubviews()
    }
}

// MARK: - One round

private final class DrawStepView: UIControl {

    var onTap: ((MatchDTO) -> Void)?

    private let roundLabel = UILabel()
    private let ball = DrawBallView()
    private let resultLabel = UILabel()
    private let nameLabel = UILabel()
    private var match: MatchDTO?

    init() {
        super.init(frame: .zero)
        let caption = UIFontMetrics(forTextStyle: .caption1).scaledFont(for: .systemFont(ofSize: 13, weight: .semibold))
        for label in [roundLabel, nameLabel] {
            label.font = caption
            label.numberOfLines = 2
        }
        roundLabel.numberOfLines = 1
        resultLabel.font = .stage(19, relativeTo: .callout)
        for label in [roundLabel, resultLabel, nameLabel] {
            label.textAlignment = .center
            label.adjustsFontForContentSizeCategory = true
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.6
        }
        let stack = UIStackView(arrangedSubviews: [roundLabel, ball, resultLabel, nameLabel])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 6
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 1),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -1),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor),
            ball.widthAnchor.constraint(equalToConstant: 48),
            ball.heightAnchor.constraint(equalToConstant: 48),
            roundLabel.widthAnchor.constraint(lessThanOrEqualTo: stack.widthAnchor),
            resultLabel.widthAnchor.constraint(lessThanOrEqualTo: stack.widthAnchor),
            nameLabel.widthAnchor.constraint(lessThanOrEqualTo: stack.widthAnchor)
        ])
        addAction(UIAction { [weak self] _ in
            guard let self, let match = self.match else { return }
            self.onTap?(match)
        }, for: .touchUpInside)
        isAccessibilityElement = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isHighlighted: Bool { didSet { alpha = isHighlighted ? 0.6 : 1 } }

    func show(_ step: Draw.Step?, ink: UIColor) {
        for label in [roundLabel, resultLabel, nameLabel] { label.textColor = ink }
        ball.ring = ink
        // An empty step keeps its height, so the panel never changes size.
        roundLabel.text = step.map { RoundName.short($0.round) } ?? " "
        resultLabel.text = " "
        nameLabel.text = " "
        match = nil
        ball.players = []

        if let step {
            switch step.kind {
            case .played(let opponent, let score, let other, _), .playing(let opponent, let score, let other):
                ball.players = [opponent].compactMap { $0 }
                resultLabel.text = "\(score)–\(other)"
                nameLabel.text = opponent?.familyName ?? L10n.Common.tbd
                match = step.match
            case .next(let opponent):
                ball.players = [opponent]
                resultLabel.text = step.date.map { AppDateFormatter.display(AppDateFormatter.Template.dayShortMonth).string(from: $0) } ?? "–"
                nameLabel.text = opponent.familyName
                match = step.match
            case .open(let candidates):
                ball.players = candidates
                if candidates.count <= 1 {
                    nameLabel.text = candidates.first?.familyName ?? L10n.Common.tbd
                } else {
                    nameLabel.text = L10n.Draw.candidates(candidates.count)
                }
                resultLabel.text = step.date.map { AppDateFormatter.display(AppDateFormatter.Template.dayShortMonth).string(from: $0) } ?? "–"
            }
        }
        isEnabled = match != nil
        isAccessibilityElement = step != nil
        accessibilityTraits = match == nil ? .staticText : .button
        accessibilityLabel = step.map { [RoundName.localized($0.round), nameLabel.text, resultLabel.text].compactMap { $0 }.joined(separator: ", ") }
    }
}

/// One opponent's portrait, or a pie in the colours of all who are possible.
private final class DrawBallView: UIView {

    var ring: UIColor = .white { didSet { layer.borderColor = ring.cgColor } }
    var players: [StagePlayer] = [] {
        didSet { if players != oldValue { update() } }
    }

    private let imageView = UIImageView()
    private var task: Task<Void, Never>?

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        layer.cornerRadius = 24
        isOpaque = false
        contentMode = .redraw
        backgroundColor = .clear
        imageView.contentMode = .scaleAspectFill
        imageView.frame = bounds
        imageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(imageView)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func update() {
        task?.cancel()
        imageView.image = nil
        layer.borderWidth = players.isEmpty ? 0 : 2
        setNeedsDisplay()
        guard players.count == 1, let address = players[0].photoURL else { return }
        if let image = PortraitStore.cached(address) { imageView.image = image; return }
        task = Task { [weak self] in
            let image = await PortraitStore.load(address)
            if !Task.isCancelled { self?.imageView.image = image }
        }
    }

    override func draw(_ rect: CGRect) {
        let middle = CGPoint(x: bounds.midX, y: bounds.midY), slice = 2 * CGFloat.pi / CGFloat(max(players.count, 1))
        for (index, player) in players.enumerated() {
            let wedge = UIBezierPath()
            wedge.move(to: middle)
            let from = CGFloat(index) * slice - .pi / 2
            wedge.addArc(withCenter: middle, radius: bounds.width / 2, startAngle: from, endAngle: from + slice, clockwise: true)
            player.style.uiColor.setFill()
            wedge.fill()
        }
        guard players.count == 1 else { return }
        let text = NSAttributedString(string: players[0].initials, attributes: [
            .font: UIFont.systemFont(ofSize: 16, weight: .heavy, width: .expanded), .foregroundColor: players[0].style.uiInk
        ])
        let size = text.size()
        text.draw(at: CGPoint(x: middle.x - size.width / 2, y: middle.y - size.height / 2))
    }
}

private extension RoundName {
    /// "Quarter" instead of "Quarter Final", and no "(Held Over)".
    static func short(_ raw: String) -> String {
        let base = raw.replacing(/[\/(].*$/, with: "").trimmingCharacters(in: .whitespaces)
        let lower = base.lowercased()
        if lower.contains("quarter") { return L10n.Draw.quarterShort }
        if lower.contains("semi"), !lower.contains("group") { return L10n.Draw.semiShort }
        return localized(base)
    }
}
