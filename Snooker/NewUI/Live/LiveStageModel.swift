//
//  LiveStageModel.swift
//  Snooker
//
//  State of the new Live screen. Loading and Live Activities stay with the
//  classic LiveScoreViewModel, so both interfaces follow matches the same way;
//  this only listens to it and keeps the raw matches it needs for the frames.
//

import Foundation
import Observation

@Observable
final class LiveStageModel {

    struct NextMatch {
        let match: MatchDTO
        let duel: Duel
        let round: String
        let tournamentID: String
        let tournament: String
    }

    struct LastFinal {
        let tournamentID: String
        let tournament: String
        let final: SeasonFinal
    }

    private(set) var playing: [LiveMatch] = []
    /// Whatever else the feed carries: about to start, or just finished.
    private(set) var others: [Duel] = []
    private(set) var followed: Set<String> = []
    private(set) var hasLoaded = false
    private(set) var hasFailed = false
    private(set) var next: NextMatch?
    private(set) var lastFinal: LastFinal?
    var selectedID: String?

    var selected: LiveMatch? { playing.first { $0.id == selectedID } }

    @ObservationIgnored var onRoute: ((LiveScoreRoute) -> Void)?
    @ObservationIgnored private let feed: LiveFeed
    @ObservationIgnored private let classic: LiveScoreViewModel
    /// Match ids as the classic view model has them; empty after a failed request.
    private var order: [String] = []
    @ObservationIgnored private var following: Task<Void, Never>?
    @ObservationIgnored private var quietLoad: Task<Void, Never>?
    @ObservationIgnored private var quietLoadedAt: Date?

    init(service: LiveScoreServiceProtocol = LiveScoreService()) {
        feed = LiveFeed(service: service)
        classic = LiveScoreViewModel(service: feed)
        classic.delegate = self
    }

    // MARK: Loading

    /// Loads now and keeps the scores current for as long as the page is visible.
    func startFollowing() {
        following?.cancel()
        following = Task { [weak self] in
            while !Task.isCancelled {
                self?.classic.loadData()
                guard let pause = self?.pauseBetweenLoads else { return }
                try? await Task.sleep(for: pause)
            }
        }
        refreshFollowed()
    }

    func stopFollowing() {
        following?.cancel()
        following = nil
    }

    func refresh() { classic.refreshData() }

    private var pauseBetweenLoads: Duration {
        if !hasLoaded || !playing.isEmpty { return .seconds(20) }
        // Nobody is playing: look often only when a match is about to begin.
        let wait = next?.duel.date?.timeIntervalSinceNow ?? .infinity
        return wait < 900 ? .seconds(60) : .seconds(300)
    }

    private func update() {
        guard let matches = feed.latest else {
            // A failed refresh keeps showing what is already there.
            hasFailed = !hasLoaded
            return
        }
        hasFailed = false
        let visible = UserDefaults.standard.bool(forKey: "hide_tbd_matches") ? matches.filter { !$0.hasBothPlayersTBD } : matches
        let all = visible.map(LiveMatch.init(match:))
        playing = all.filter { $0.duel.phase != .upcoming && $0.duel.phase != .finished }
        others = all.map(\.duel).filter { $0.phase == .upcoming || $0.phase == .finished }
        if !playing.contains(where: { $0.id == selectedID }) {
            selectedID = (playing.first { $0.duel.phase == .live } ?? playing.first)?.id
        }
        hasLoaded = true
        refreshFollowed()
        if playing.isEmpty { loadQuiet() }
    }

    // MARK: Between matches

    /// The next match and the last final, for when nobody is playing.
    private func loadQuiet() {
        let isFresh = quietLoadedAt.map { Date().timeIntervalSince($0) < 900 } ?? false
        let hasStarted = next?.duel.date.map { $0 < Date() } ?? false
        guard quietLoad == nil, !isFresh || hasStarted else { return }
        quietLoad = Task {
            async let next = Self.fetchNext()
            async let final = Self.fetchLastFinal()
            if let next = await next { self.next = next }
            if let final = await final { lastFinal = final }
            quietLoadedAt = Date()
            quietLoad = nil
        }
    }

    private static func fetchNext() async -> NextMatch? {
        guard let tournament = try? await SupabaseAPI.fetchTournamentWithMatches() else { return nil }
        let days = MatchDay.days(of: tournament.matches, draw: Draw(matches: tournament.matches))
        let duels = days.flatMap { day in day.groups.flatMap { group in group.duels.map { (group.id, $0) } } }
        // A few minutes late still counts as next; it may simply not have started yet.
        let upcoming = duels.filter { $0.1.phase == .upcoming && ($0.1.date ?? .distantPast) > Date().addingTimeInterval(-1800) }
        guard let (round, duel) = upcoming.min(by: { ($0.1.date ?? .distantFuture) < ($1.1.date ?? .distantFuture) }),
              let match = tournament.matches.first(where: { $0.id == duel.id }) else { return nil }
        return NextMatch(match: match, duel: duel, round: round, tournamentID: tournament.id,
                         tournament: SeasonHubViewModel.names(for: tournament.name).full)
    }

    private static func fetchLastFinal() async -> LastFinal? {
        let service = SeasonListService()
        guard let seasons = try? await service.fetchAvailableSeasons(),
              let season = seasons.first(where: \.current) ?? seasons.first,
              let tournaments = try? await service.fetchTournaments(for: season.id) else { return nil }
        let today = AppDateFormatter.parser("yyyy-MM-dd").string(from: Date())
        let ended = tournaments
            .filter { SeasonHubViewModel.isMainEvent($0.name) && $0.endDate <= today }
            .sorted { $0.endDate > $1.endDate }
        // Some past events exist twice, one of them without its final.
        for tournament in ended.prefix(4) {
            guard let final = await SeasonFinalStore.fetch(tournamentID: tournament.id) else { continue }
            return LastFinal(tournamentID: tournament.id, tournament: SeasonHubViewModel.names(for: tournament.name).full, final: final)
        }
        return nil
    }

    // MARK: Actions

    func openMatch(_ id: String) {
        guard let match = match(id) else { return }
        var presentation = LiveScoreCellPresentation(match: match)
        if presentation.tournamentName == nil, next?.match.id == id { presentation.tournamentName = next?.tournament }
        onRoute?(.matchDetail(presentation: presentation))
    }

    func openPlayer(_ player: StagePlayer) {
        let pool = (feed.latest ?? feed.lastGood) + [next?.match].compactMap { $0 }
        guard let match = pool.first(where: { $0.homePlayerId == player.id || $0.awayPlayerId == player.id }) else { return }
        let cell = LiveScoreCellPresentation(match: match)
        onRoute?(.playerDetail(presentation: match.homePlayerId == player.id ? cell.homePlayerDetailPresentation() : cell.awayPlayerDetailPresentation()))
    }

    private func match(_ id: String) -> MatchDTO? {
        (feed.lastGood + [next?.match].compactMap { $0 }).first { $0.id == id }
    }

    // MARK: Live Activities

    /// Only for matches being played, as in the classic screen.
    func canFollow(_ match: LiveMatch) -> Bool {
        order.contains(match.id) && feed.lastGood.first { $0.id == match.id }.map { ["live", "break"].contains($0.status.lowercased()) } ?? false
    }

    func toggleFollow(_ id: String) {
        guard let index = order.firstIndex(of: id) else { return }
        classic.toggleFollow(at: index)
        refreshFollowed()
    }

    private func refreshFollowed() {
        followed = Set(order.indices.filter { classic.isFollowing(at: $0) }.map { order[$0] })
    }
}

extension LiveStageModel: LiveScoreViewModelDelegate {
    func handleOutput(_ output: LiveScoreViewModelOutput) {
        switch output {
        case .displayMatches(let matches): order = matches.map(\.matchId)
        case .showEmptyState, .showError: update()
        case .updateFollow: refreshFollowed()
        case .showLoading: break
        }
        if case .displayMatches = output { update() }
    }

    func navigate(to route: LiveScoreRoute) { onRoute?(route) }
}

/// Passes the feed on to the classic view model and remembers it.
private final class LiveFeed: LiveScoreServiceProtocol {
    private let service: LiveScoreServiceProtocol
    /// Nil after a failed request.
    private(set) var latest: [MatchDTO]?
    private(set) var lastGood: [MatchDTO] = []

    init(service: LiveScoreServiceProtocol) { self.service = service }

    func fetchLiveMatches() async throws -> [MatchDTO] {
        do {
            let matches = try await service.fetchLiveMatches()
            latest = matches
            lastGood = matches
            return matches
        } catch {
            latest = nil
            throw error
        }
    }
}
