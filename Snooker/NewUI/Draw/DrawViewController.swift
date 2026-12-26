//
//  DrawViewController.swift
//  Snooker
//
//  The tournament as a ring, and the selected player's path below it.
//

import UIKit

final class DrawViewController: UIViewController {

    var onPlayer: ((PlayerDetailPresentation) -> Void)?
    var onMatch: ((HomeCellPresentation) -> Void)?
    /// Opens the list of every round.
    var onFullDraw: (() -> Void)?

    private let draw: Draw
    private let matches: [MatchDTO]
    private let ring: DrawRingView
    private let path = DrawPathView()
    private let titleLabel = UILabel()
    private var selected: Int
    private var hasOpened = false

    /// Nil when the tournament can't be shown as a ring.
    init?(matches: [MatchDTO], title: String) {
        guard let draw = Draw(matches: matches), let first = Self.openingSeat(in: draw) else { return nil }
        self.draw = draw
        self.matches = matches
        selected = first
        let final = draw.rounds.last?.nodes.first?.match?.startDateTime.flatMap { try? Date($0, strategy: .iso8601) }
        let day = final.map { AppDateFormatter.display(AppDateFormatter.Template.dayShortMonth).string(from: $0) }
        ring = DrawRingView(draw: draw, selected: first, centerText: [L10n.Round.final, day].compactMap { $0 }.joined(separator: "\n"))
        super.init(nibName: nil, bundle: nil)
        titleLabel.text = SeasonHubViewModel.names(for: title).full
        hidesBottomBarWhenPushed = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// The champion; before that whoever is playing, or plays next.
    private static func openingSeat(in draw: Draw) -> Int? {
        if let champion = draw.champion { return champion }
        let known = draw.seats.indices.filter { draw.seats[$0] != nil }
        var next: (seat: Int, date: Date)?
        for seat in known {
            switch draw.outcome(of: seat) {
            case .playing: return seat
            case .next(let date?) where next.map({ date < $0.date }) ?? true: next = (seat, date)
            default: continue
            }
        }
        return next?.seat ?? known.first { draw.isAlive($0, before: draw.rounds.count) } ?? known.first
    }

    /// Grows out of the small ring that was tapped (iOS 18 and later).
    func zoom(from source: UIView?) {
        guard #available(iOS 18.0, *), source != nil, !UIAccessibility.isReduceMotionEnabled else { return }
        let options = UIViewController.Transition.ZoomOptions()
        // On the ring itself a finger looks for players; it must not drag the page away.
        options.interactiveDismissShouldBegin = { [weak self] context in
            guard let self else { return true }
            return context.willBegin && !self.ring.frame.contains(context.location)
        }
        preferredTransition = .zoom(options: options) { [weak source] _ in source }
    }

    // MARK: Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        navigationItem.largeTitleDisplayMode = .never

        let clear = UINavigationBarAppearance()
        clear.configureWithTransparentBackground()
        navigationItem.standardAppearance = clear
        navigationItem.scrollEdgeAppearance = clear

        var items: [UIBarButtonItem] = [
            UIBarButtonItem(title: L10n.Draw.fullDraw, image: UIImage(systemName: "list.bullet.indent"), primaryAction: UIAction { [weak self] _ in self?.onFullDraw?() })
        ]
        items[0].accessibilityLabel = L10n.Draw.fullDraw
        if ring.canReplay {
            let replay = UIBarButtonItem(title: L10n.Draw.replay, image: UIImage(systemName: "play.fill"), primaryAction: UIAction { [weak self] _ in self?.ring.replay() })
            replay.accessibilityLabel = L10n.Draw.replay
            items.append(replay)
        }
        navigationItem.rightBarButtonItems = items

        titleLabel.font = .stage(26, relativeTo: .title2)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.adjustsFontSizeToFitWidth = true
        titleLabel.minimumScaleFactor = 0.5
        titleLabel.maximumContentSizeCategory = .accessibilityMedium
        titleLabel.accessibilityTraits = .header

        [titleLabel, ring, path].forEach(view.addSubview)

        ring.onSelect = { [weak self] in self?.show(seat: $0, animated: true) }
        ring.onReplay = { [weak self] in self?.path.reveal(rounds: $0) }
        path.onPlayer = { [weak self] in self?.openPlayer() }
        path.onMatch = { [weak self] in self?.onMatch?(HomeCellPresentation(match: $0)) }
        show(seat: selected, animated: false)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // A finished tournament introduces itself once, quickly; any touch stops it.
        if !hasOpened, ring.canReplay, !UIAccessibility.isVoiceOverRunning { ring.replay(pace: 0.34) }
        if !hasOpened { redrawBarButtonsOnPad() }
        hasOpened = true
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let safe = view.bounds.inset(by: view.safeAreaInsets)
        let titleHeight = titleLabel.sizeThatFits(safe.size).height
        // Side by side on a wide window or along a fold, stacked everywhere else.
        let room = view.stageRoom
        let isWide = room.isWide
        titleLabel.frame = CGRect(x: safe.minX + 20, y: safe.minY + 4, width: safe.width - 40, height: titleHeight)

        var area = CGRect(x: safe.minX, y: titleLabel.frame.maxY + 4, width: safe.width, height: 0)
        if isWide {
            let width = view.bounds.width - room.firstSide(view.bounds.width - max(360, view.bounds.width * 0.4))
            path.frame = CGRect(x: view.bounds.width - width, y: 0, width: width, height: view.bounds.height)
            path.topInset = safe.minY
            path.isTall = true
            area.size = CGSize(width: path.frame.minX - safe.minX, height: safe.maxY - area.minY)
        } else {
            path.topInset = 0
            path.isTall = room.isTable
            let height = room.isTable ? view.bounds.height - room.stageHeight(0)
                : path.fittingHeight(width: view.bounds.width) + view.safeAreaInsets.bottom
            path.frame = CGRect(x: 0, y: view.bounds.height - height, width: view.bounds.width, height: height)
            area.size.height = path.frame.minY - area.minY - (room.isTable ? StageFold.margin : 4)
        }
        let side = max(0, min(area.width, area.height, 720))
        ring.frame = CGRect(x: area.midX - side / 2, y: area.midY - side / 2, width: side, height: side)
    }

    // MARK: Content

    private func show(seat: Int, animated: Bool) {
        guard let player = draw.seats[seat] else { return }
        selected = seat
        let steps = draw.path(of: seat)
        let inRing = Set(draw.rounds.map(\.name))
        let leading = steps.prefix { !inRing.contains($0.round) }.count
        path.show(player, outcome: text(for: draw.outcome(of: seat)), steps: steps, leading: leading, columns: draw.rounds.count, animated: animated)
    }

    private func text(for outcome: Draw.Outcome) -> String {
        switch outcome {
        case .champion(let wins): return L10n.Draw.champion(wins: wins)
        case .runnerUp: return L10n.Draw.runnerUp
        case .out(let round): return L10n.Draw.out(in: RoundName.localized(round))
        case .playing: return L10n.Draw.playing
        case .waiting, .next(nil): return L10n.Draw.waiting
        case .next(let date?):
            let day = AppDateFormatter.display(AppDateFormatter.Template.dayShortMonth).string(from: date)
            let time = AppDateFormatter.display(AppDateFormatter.Template.time).string(from: date)
            return L10n.Draw.next("\(day) \(time)")
        }
    }

    private func openPlayer() {
        guard let id = draw.seats[selected]?.id,
              let match = matches.first(where: { $0.homePlayerId == id || $0.awayPlayerId == id }) else { return }
        let presentation = HomeCellPresentation(match: match)
        onPlayer?(match.homePlayerId == id ? presentation.homePlayerDetailPresentation() : presentation.awayPlayerDetailPresentation())
    }
}
