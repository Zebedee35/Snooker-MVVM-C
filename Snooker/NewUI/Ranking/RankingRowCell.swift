//
//  RankingRowCell.swift
//  Snooker
//
//  One player's prize money as a bar in their colour, measured from zero
//  against the leader's. Everything follows from the row's height, so the row
//  changes smoothly while it comes into focus.
//

import UIKit

struct RankingEntry: Hashable {
    let id: String
    let position: Int
    let player: StagePlayer
    /// Share of the leader's prize money, 0 to 1.
    let share: CGFloat
    let money: String
    let gap: String
}

final class RankingRowCell: UICollectionViewCell {

    static let reuseID = "RankingRowCell"

    /// Row heights at the current text size, for telling how far in focus the row is.
    var heights: ClosedRange<CGFloat> = 38...100
    var textScale: CGFloat = 1 { didSet { if textScale != oldValue { applyFonts() } } }

    /// Larger faces in the taller rows of a wide window.
    var faceScale: CGFloat = 1 { didSet { if faceScale != oldValue { setNeedsLayout() } } }

    private let bar = UIView()
    private let rankOnBar = UILabel()
    private let rank = UILabel()
    private let name = UILabel()
    private let money = UILabel()
    private let gap = UILabel()
    private let face = UIImageView()
    private let initials = UILabel()
    private var share: CGFloat = 0
    private var growth: CGFloat = 1
    private var style = PlayerStyle.table
    private var portrait: Task<Void, Never>?

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = false
        bar.clipsToBounds = true
        bar.layer.maskedCorners = [.layerMaxXMinYCorner, .layerMaxXMaxYCorner]
        bar.addSubview(rankOnBar)
        face.contentMode = .scaleAspectFill
        face.clipsToBounds = true
        face.layer.borderWidth = 1.5
        initials.textAlignment = .center
        face.addSubview(initials)
        // The number is dark or light depending on what it lies on, even halfway through a digit.
        [rank, bar, face, name, money, gap].forEach(contentView.addSubview)
        rank.textColor = .label
        name.layer.anchorPoint = CGPoint(x: 0, y: 0.5)
        applyFonts()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (cell: RankingRowCell, _: UITraitCollection) in cell.applyColors() }
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func applyFonts() {
        rank.font = .monospacedDigitSystemFont(ofSize: 15 * textScale, weight: .heavy)
        rankOnBar.font = rank.font
        name.font = .systemFont(ofSize: 25 * textScale, weight: .heavy, width: .expanded)
        money.font = .monospacedDigitSystemFont(ofSize: 15 * textScale, weight: .bold)
        gap.font = .monospacedDigitSystemFont(ofSize: 13 * textScale, weight: .semibold)
        initials.font = .systemFont(ofSize: 24, weight: .heavy, width: .expanded)
        setNeedsLayout()
    }

    func configure(_ entry: RankingEntry) {
        share = entry.share
        style = entry.player.style
        rank.text = "\(entry.position)"
        rankOnBar.text = rank.text
        name.text = entry.player.familyName
        money.text = entry.money
        gap.text = entry.gap
        initials.text = entry.player.initials
        accessibilityLabel = ["\(entry.position). \(entry.player.fullName)", entry.money, entry.gap].filter { !$0.isEmpty }.joined(separator: ", ")
        applyColors()
        loadPortrait(entry.player.photoURL)
        setNeedsLayout()
    }

    private func applyColors() {
        let fill = style.fill(on: traitCollection.userInterfaceStyle)
        bar.backgroundColor = fill
        face.backgroundColor = fill
        face.layer.borderColor = style.uiInk.withAlphaComponent(0.3).cgColor
        rankOnBar.textColor = style.uiInk
        initials.textColor = style.uiInk
        setNeedsLayout()
    }

    private func loadPortrait(_ address: String?) {
        portrait?.cancel()
        face.image = nil
        initials.isHidden = false
        guard let address else { return }
        portrait = Task { [weak self] in
            guard let image = await PortraitStore.thumbnail(address, side: 240), !Task.isCancelled, let self else { return }
            face.image = image
            initials.isHidden = true
        }
    }

    /// Draws the bar out from zero.
    func grow(after delay: TimeInterval) {
        growth = 0
        setNeedsLayout()
        layoutIfNeeded()
        UIView.animate(springDuration: 0.7, bounce: 0.18, delay: delay, options: .allowUserInteraction) {
            self.growth = 1
            self.setNeedsLayout()
            self.layoutIfNeeded()
        }
    }

    override var isHighlighted: Bool {
        didSet { UIView.animate(withDuration: 0.15, delay: 0, options: .allowUserInteraction) { self.contentView.alpha = self.isHighlighted ? 0.7 : 1 } }
    }

    // MARK: Layout

    override func layoutSubviews() {
        super.layoutSubviews()
        let size = contentView.bounds.size, middle = size.height / 2
        let span = heights.upperBound - heights.lowerBound
        let focus = span > 0 ? min(1, max(0, (size.height - heights.lowerBound) / span)) : 0

        let width = share * growth * (size.width - 16)
        // Starts off screen, so that the shortest bars still end in a full half circle.
        let lead = size.height
        bar.frame = CGRect(x: -lead, y: 1.5, width: lead + width, height: size.height - 3)
        bar.layer.cornerRadius = (size.height - 3) / 2

        rank.sizeToFit()
        // Bars too short to carry their number leave it in a column of its own.
        let carriesRank = share * (size.width - 16) >= 18 + rank.bounds.width
        let inset: CGFloat = carriesRank ? 14 : 40, nameStart = carriesRank ? inset + 38 * textScale : inset + rank.bounds.width + 12
        rankOnBar.isHidden = !carriesRank
        rank.center = CGPoint(x: inset + rank.bounds.width / 2, y: middle)
        rankOnBar.bounds = rank.bounds
        rankOnBar.center = CGPoint(x: lead + rank.center.x, y: middle - 1.5)

        // The name goes inside the bar when the resting row has room for it there.
        let natural = name.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: size.height))
        let restingScale: CGFloat = 0.62, restingFace = 30 * faceScale
        let isInside = share * (size.width - 16) >= nameStart + natural.width * restingScale + restingFace + 18
        var scale = restingScale + (1 - restingScale) * focus
        let side: CGFloat, faceX: CGFloat, nameX: CGFloat, ink: UIColor
        if isInside {
            let free = share * (size.width - 16) - nameStart - 16
            // Text and face share the bar; the face gives way first, down to a size
            // that still clears the line below it.
            let open = min(82 * faceScale, max(44, free - max(natural.width, gap.intrinsicContentSize.width)))
            side = restingFace + (open - restingFace) * focus
            scale = min(scale, max(0.4, (free - side) / natural.width))
            faceX = width - side - 4 - 4 * focus
            nameX = nameStart
            ink = style.uiInk
        } else {
            side = restingFace + 34 * faceScale * focus
            faceX = max(nameStart - 2, width - side - 3)
            nameX = faceX + side + 10
            scale = min(scale, max(0.4, (size.width - nameX - 12) / natural.width))
            ink = .label
        }
        face.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        face.center = CGPoint(x: faceX + side / 2, y: middle)
        face.layer.cornerRadius = side / 2
        initials.bounds = CGRect(origin: .zero, size: initials.intrinsicContentSize)
        initials.center = CGPoint(x: side / 2, y: side / 2)
        initials.transform = CGAffineTransform(scaleX: side * 0.36 / 24, y: side * 0.36 / 24)

        name.textColor = ink
        name.bounds = CGRect(origin: .zero, size: natural)
        name.transform = CGAffineTransform(scaleX: scale, y: scale)
        let line = 18 * textScale
        name.center = CGPoint(x: nameX, y: middle - line * focus)

        for (label, row) in [(money, 0.35), (gap, 1.35)] {
            label.textColor = ink
            label.alpha = max(0, focus * 2 - 1)
            label.sizeToFit()
            label.frame.size.width = min(label.bounds.width, size.width - nameX - 10)
            label.frame.origin = CGPoint(x: nameX, y: middle + line * CGFloat(row) - 2)
        }
    }
}
