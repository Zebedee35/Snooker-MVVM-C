//
//  RankingStageViewController.swift
//  Snooker
//
//  The ranking as a race: every bar is prize money. UIKit, because the row in
//  focus changes height on every frame of a scroll through 128 players.
//

import UIKit

final class RankingStageViewController: UIViewController {

    /// Everyone in the list as it stands, and who was picked.
    var onPlayer: (([PlayerDetailPresentation], Int) -> Void)?

    private let service: RankingServiceProtocol
    private var all: [RankingEntry] = []
    private var shown: [RankingEntry] = []
    private var details: [String: PlayerDetailPresentation] = [:]
    private var loadedAt: Date?
    private var loading: Task<Void, Never>?
    private var hasGrown = false
    private var lastTick = 0

    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let searchButton = UIButton(configuration: .plain())
    private let searchBar = UISearchBar()
    private let layout = FocusLayout()
    private lazy var list = UICollectionView(frame: .zero, collectionViewLayout: layout)
    private let ticker = UISelectionFeedbackGenerator()

    init(service: RankingServiceProtocol = RankingService()) {
        self.service = service
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Loading, failure or nothing found. Covers only the list, between the search field and the keyboard.
    private var message: UIContentUnavailableConfiguration? {
        didSet {
            messageView.isHidden = message == nil
            if let message { messageView.configuration = message }
        }
    }
    private let messageView = UIContentUnavailableView(configuration: .empty())

    private var textScale: CGFloat {
        min(1.3, max(1, UIFontMetrics(forTextStyle: .body).scaledValue(for: 100, compatibleWith: traitCollection) / 100))
    }

    // MARK: Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        buildHeader()
        buildList()
        applyTextSize()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (page: RankingStageViewController, _: UITraitCollection) in page.applyTextSize() }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
        // The ranking changes after tournaments, not by the minute.
        if loadedAt.map({ Date().timeIntervalSince($0) > 900 }) ?? true { load() }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }

    private func buildHeader() {
        titleLabel.text = L10n.Ranking.title
        titleLabel.font = .stage(30, relativeTo: .largeTitle)
        titleLabel.accessibilityTraits = .header
        subtitleLabel.text = L10n.RankingStage.subtitle
        subtitleLabel.font = UIFontMetrics(forTextStyle: .subheadline).scaledFont(for: .systemFont(ofSize: 15, weight: .medium))
        subtitleLabel.textColor = .secondaryLabel
        for label in [titleLabel, subtitleLabel] {
            label.adjustsFontForContentSizeCategory = true
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.6
            label.maximumContentSizeCategory = .extraExtraLarge
            // The header keeps its own height; the list takes whatever is left.
            label.setContentHuggingPriority(.required, for: .vertical)
        }
        searchButton.configuration?.image = UIImage(systemName: "magnifyingglass", withConfiguration: UIImage.SymbolConfiguration(pointSize: 19, weight: .bold))
        searchButton.tintColor = .label
        searchButton.accessibilityLabel = L10n.Ranking.searchPlaceholder
        searchButton.addAction(UIAction { [weak self] _ in self?.setSearching(true) }, for: .touchUpInside)
        searchBar.placeholder = L10n.Ranking.searchPlaceholder
        searchBar.searchBarStyle = .minimal
        searchBar.autocorrectionType = .no
        searchBar.showsCancelButton = true
        searchBar.delegate = self
        searchBar.alpha = 0
        searchBar.isHidden = true

        let titles = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        titles.axis = .vertical
        titles.spacing = 4
        messageView.isHidden = true
        // Even hidden it takes part in the layout, and must not pull the list down to its own size.
        messageView.setContentHuggingPriority(.fittingSizeLevel, for: .vertical)
        messageView.setContentCompressionResistancePriority(.fittingSizeLevel, for: .vertical)
        for item in [titles, searchButton, searchBar, list, messageView] as [UIView] {
            item.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(item)
        }
        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            titles.topAnchor.constraint(equalTo: safe.topAnchor, constant: 8),
            titles.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 20),
            titles.trailingAnchor.constraint(lessThanOrEqualTo: searchButton.leadingAnchor, constant: -8),
            searchButton.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -8),
            searchButton.centerYAnchor.constraint(equalTo: titles.centerYAnchor),
            searchButton.widthAnchor.constraint(equalToConstant: 48),
            searchButton.heightAnchor.constraint(equalToConstant: 48),
            searchBar.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 8),
            searchBar.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -8),
            searchBar.centerYAnchor.constraint(equalTo: titles.centerYAnchor),
            list.topAnchor.constraint(equalTo: titles.bottomAnchor, constant: 12),
            list.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            list.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            list.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            messageView.topAnchor.constraint(equalTo: list.topAnchor),
            messageView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            messageView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            messageView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor)
        ])
    }

    private func buildList() {
        list.backgroundColor = .clear
        list.showsVerticalScrollIndicator = false
        list.alwaysBounceVertical = true
        list.keyboardDismissMode = .onDrag
        list.dataSource = self
        list.delegate = self
        list.register(RankingRowCell.self, forCellWithReuseIdentifier: RankingRowCell.reuseID)
        let refresh = UIRefreshControl()
        refresh.addAction(UIAction { [weak self] _ in self?.load() }, for: .valueChanged)
        list.refreshControl = refresh
    }

    private func applyTextSize() {
        layout.rowHeight = 38 * textScale
        layout.focusHeight = 100 * textScale
        list.reloadData()
    }

    // MARK: Loading

    private func load() {
        guard loading == nil else { return }
        if all.isEmpty { message = UIContentUnavailableConfiguration.loading() }
        loading = Task { [weak self] in
            guard let service = self?.service else { return }
            let result = try? await service.fetchRankings()
            self?.show(result)
        }
    }

    private func show(_ rankings: [RankingDTO]?) {
        loading = nil
        list.refreshControl?.endRefreshing()
        guard let rankings else {
            // A failed refresh keeps the list that is already there.
            if all.isEmpty {
                var failure = UIContentUnavailableConfiguration.empty()
                failure.text = L10n.Common.genericError
                failure.button = .borderedProminent()
                failure.button.title = L10n.SeasonHub.retry
                failure.buttonProperties.primaryAction = UIAction { [weak self] _ in self?.load() }
                message = failure
            }
            return
        }
        loadedAt = Date()
        let most = rankings.compactMap(\.prizeMoney).max() ?? 0
        var above: (player: StagePlayer, money: Double)?
        all = rankings.compactMap { ranking in
            let player = ranking.player
            guard let stage = StagePlayer(id: ranking.playerId, player: player) else { return nil }
            let money = ranking.prizeMoney ?? 0
            defer { above = (stage, money) }
            details[ranking.playerId] = RankCellPresentation(ranking: ranking).playerDetailPresentation()
            return RankingEntry(
                id: ranking.playerId, position: ranking.position, player: stage,
                share: most > 0 ? CGFloat(money / most) : 0, money: Self.pounds(money),
                gap: above.map {
                    // Level players have no gap to tell.
                    $0.money > money ? L10n.RankingStage.behind(Self.pounds($0.money - money), $0.player.familyName) : ""
                } ?? L10n.RankingStage.leader
            )
        }
        filter()
    }

    /// Prize money is paid in pounds in every language; only the writing differs.
    private static func pounds(_ amount: Double) -> String {
        amount.formatted(.currency(code: "GBP").precision(.fractionLength(0)).locale(LanguageManager.shared.locale))
    }

    // MARK: Searching

    private func setSearching(_ isSearching: Bool) {
        searchBar.isHidden = false
        if isSearching { searchBar.becomeFirstResponder() } else { searchBar.resignFirstResponder() }
        let animator = UIViewPropertyAnimator(duration: 0.22, curve: .easeOut) {
            self.searchBar.alpha = isSearching ? 1 : 0
            [self.titleLabel, self.subtitleLabel, self.searchButton].forEach { $0.alpha = isSearching ? 0 : 1 }
        }
        animator.addCompletion { _ in self.searchBar.isHidden = !isSearching }
        animator.startAnimation()
        guard !isSearching, searchBar.text?.isEmpty == false else { return }
        searchBar.text = nil
        filter()
    }

    private func filter() {
        let words = (searchBar.text ?? "").split(separator: " ")
        shown = words.isEmpty ? all : all.filter { entry in
            words.allSatisfy { entry.player.fullName.localizedStandardContains($0) }
        }
        if shown.isEmpty {
            var empty = words.isEmpty ? UIContentUnavailableConfiguration.empty() : .search()
            empty.text = words.isEmpty ? L10n.Ranking.empty : L10n.RankingStage.noMatch
            empty.secondaryText = nil
            message = empty
        } else {
            message = nil
        }
        list.reloadData()
        if !words.isEmpty { list.contentOffset.y = -list.adjustedContentInset.top }
        growOnce()
    }

    private func growOnce() {
        guard !hasGrown, !shown.isEmpty else { return }
        hasGrown = true
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        list.layoutIfNeeded()
        for case let cell as RankingRowCell in list.visibleCells {
            cell.grow(after: Double(list.indexPath(for: cell)?.item ?? 0) * 0.025)
        }
    }

    // MARK: Coming back

    /// Brings a player into focus, so the list stands where the reader left off.
    func focus(playerID: String) {
        guard let index = shown.firstIndex(where: { $0.id == playerID }) else { return }
        list.setContentOffset(CGPoint(x: 0, y: layout.offset(focusing: index)), animated: false)
        list.layoutIfNeeded()
        lastTick = index
    }
}

extension RankingStageViewController: UICollectionViewDataSource, UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { shown.count }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: RankingRowCell.reuseID, for: indexPath)
        if let row = cell as? RankingRowCell {
            row.heights = layout.rowHeight...layout.focusHeight
            row.textScale = textScale
            row.configure(shown[indexPath.item])
        }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        view.endEditing(true)
        let id = shown[indexPath.item].id
        let players = shown.compactMap { details[$0.id] }
        guard let index = players.firstIndex(where: { $0.playerId == id }) else { return }
        onPlayer?(players, index)
    }

    func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint, targetContentOffset: UnsafeMutablePointer<CGPoint>) {
        targetContentOffset.pointee.y = layout.restingOffset(near: targetContentOffset.pointee.y)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        let index = Int(layout.focus.rounded())
        guard index != lastTick else { return }
        lastTick = index
        if scrollView.isTracking || scrollView.isDecelerating { ticker.selectionChanged() }
    }
}

extension RankingStageViewController: UISearchBarDelegate {
    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) { filter() }
    func searchBarCancelButtonClicked(_ searchBar: UISearchBar) { setSearching(false) }
    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) { searchBar.resignFirstResponder() }
}
