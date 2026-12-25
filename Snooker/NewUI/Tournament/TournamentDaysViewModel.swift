//
//  TournamentDaysViewModel.swift
//  Snooker
//

import Foundation
import Observation

@Observable
final class TournamentDaysViewModel {

    private(set) var title = ""
    private(set) var place = ""
    private(set) var dates = ""
    /// Days until the first match, while the tournament hasn't started.
    private(set) var daysToGo: Int?
    private(set) var days: [MatchDay] = []
    private(set) var draw: Draw?
    private(set) var showsDraw = false
    private(set) var hasLoaded = false
    private(set) var hasFailed = false
    var selectedDay: Date?

    @ObservationIgnored private(set) var matches: [MatchDTO] = []
    @ObservationIgnored private(set) var rawName = ""

    @ObservationIgnored private let service: HomeServiceProtocol
    @ObservationIgnored private let requestedID: String?
    @ObservationIgnored private var loadedID: String?
    @ObservationIgnored private var following: Task<Void, Never>?

    /// Without an id this follows whichever tournament is on, or comes next.
    init(tournamentID: String? = nil, service: HomeServiceProtocol = HomeService()) {
        requestedID = tournamentID
        self.service = service
    }

    // MARK: Loading

    /// Loads now and keeps the scores current for as long as the page is visible.
    func startFollowing() {
        following?.cancel()
        following = Task { [weak self] in
            while !Task.isCancelled {
                await self?.reload()
                guard let pause = self?.pauseBetweenLoads else { return }
                try? await Task.sleep(for: pause)
            }
        }
    }

    func stopFollowing() {
        following?.cancel()
        following = nil
    }

    private var pauseBetweenLoads: Duration {
        if days.contains(where: \.isLive) { return .seconds(20) }
        return days.contains { $0.phase == .today } ? .seconds(60) : .seconds(900)
    }

    func reload() async {
        do {
            let tournament = try await service.fetchTournament(id: requestedID)
            guard !Task.isCancelled else { return }
            show(tournament)
            hasLoaded = true
            hasFailed = false
        } catch {
            // A failed refresh keeps showing what is already there.
            if !Task.isCancelled { hasFailed = !hasLoaded }
        }
    }

    private func show(_ tournament: TournamentWithMatchesDTO) {
        matches = tournament.matches
        rawName = tournament.name
        let isQualifier = TournamentClassifier.isQualifier(tournament.name)
        title = isQualifier ? tournament.name : SeasonHubViewModel.names(for: tournament.name).full
        place = [tournament.city, tournament.country].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")

        let parser = AppDateFormatter.parser("yyyy-MM-dd")
        if let start = parser.date(from: tournament.startDate), let end = parser.date(from: tournament.endDate), start <= end {
            dates = AppDateFormatter.dateInterval().string(from: start, to: end)
        }

        draw = Draw(matches: tournament.matches)
        showsDraw = !tournament.matches.isEmpty && !isQualifier && (TournamentClassifier.isMain(tournament.name)
            || tournament.matches.contains { MatchRoundCategory.category(for: $0.round) == .final })

        let hidesUndecided = UserDefaults.standard.bool(forKey: "hide_tbd_matches")
        let visible = hidesUndecided ? tournament.matches.filter { !$0.hasBothPlayersTBD } : tournament.matches
        let newDays = MatchDay.days(of: visible, draw: Self.redrawsEveryRound(tournament.name) ? nil : draw)
        if newDays != days { days = newDays }

        let calendar = Calendar.current
        let firstDay = days.first?.id ?? parser.date(from: tournament.startDate)
        let toGo = firstDay.flatMap { calendar.dateComponents([.day], from: calendar.startOfDay(for: Date()), to: $0).day }
        daysToGo = toGo.flatMap { $0 > 0 ? $0 : nil }

        // Refreshing never moves the reader; another tournament starts over.
        if tournament.id != loadedID || !days.contains(where: { $0.id == selectedDay }) {
            selectedDay = MatchDay.opening(in: days)?.id
        }
        loadedID = tournament.id
    }

    /// These draw lots again after each round, so nobody can be named in advance.
    private static func redrawsEveryRound(_ name: String) -> Bool {
        let lower = name.lowercased()
        return lower.contains("british open") || lower.contains("shoot out")
    }

    // MARK: Lookup

    func match(id: String) -> MatchDTO? { matches.first { $0.id == id } }

    func presentation(of player: StagePlayer) -> PlayerDetailPresentation? {
        guard let match = matches.first(where: { $0.homePlayerId == player.id || $0.awayPlayerId == player.id }) else { return nil }
        let cell = HomeCellPresentation(match: match)
        return match.homePlayerId == player.id ? cell.homePlayerDetailPresentation() : cell.awayPlayerDetailPresentation()
    }
}
