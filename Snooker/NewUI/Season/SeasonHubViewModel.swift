//
//  SeasonHubViewModel.swift
//  Snooker
//
//  The season as a rack of balls: one per main event, each showing its
//  champion once the final has been played.
//

import Foundation
import Observation

struct SeasonFinal: Codable, Hashable {
    let champion: StagePlayer
    let runnerUp: StagePlayer
    let championScore: Int
    let runnerUpScore: Int
}

struct SeasonEvent: Identifiable {
    enum Phase { case finished, playing, upcoming }

    let id: String
    let name: String
    let shortName: String
    let city: String
    let dates: String
    let startDay: String
    let daysToGo: Int
    let period: ClosedRange<Date>
    let phase: Phase
    var final: SeasonFinal?
}

@Observable
final class SeasonHubViewModel {

    private(set) var events: [SeasonEvent] = []
    private(set) var seasons: [SeasonsDTO] = []
    private(set) var season: SeasonsDTO?
    private(set) var isLoading = false
    private(set) var hasFailed = false
    var selectedID: String?

    /// The event the season currently revolves around: on now, or up next.
    private(set) var focusID: String?

    @ObservationIgnored private let service: SeasonListServiceProtocol
    @ObservationIgnored private var loadTask: Task<Void, Never>?

    init(service: SeasonListServiceProtocol = SeasonListService()) {
        self.service = service
    }

    var selected: SeasonEvent? { events.first { $0.id == selectedID } }

    var selectedStyle: PlayerStyle { selected?.final?.champion.style ?? .table }

    func position(of event: SeasonEvent) -> Int {
        (events.firstIndex { $0.id == event.id } ?? 0) + 1
    }

    func titles(of player: StagePlayer) -> Int {
        events.filter { $0.final?.champion.id == player.id }.count
    }

    // MARK: Loading

    func load() {
        guard events.isEmpty, !isLoading else { return }
        reload(seasonID: nil)
    }

    /// Picks up finals played, and days passed, since the screen was last shown.
    func refresh() {
        guard !isLoading, !events.isEmpty else { return load() }
        reload(seasonID: season?.id, keepingSelection: true)
    }

    func select(season: SeasonsDTO) {
        guard season != self.season else { return }
        reload(seasonID: season.id)
    }

    private func reload(seasonID: Int?, keepingSelection: Bool = false) {
        loadTask?.cancel()
        isLoading = true
        hasFailed = false
        loadTask = Task {
            do {
                if seasons.isEmpty { seasons = try await service.fetchAvailableSeasons() }
                let target = seasons.first { $0.id == seasonID } ?? seasons.first { $0.current } ?? seasons.first
                guard let target else { throw URLError(.resourceUnavailable) }

                let tournaments = try await service.fetchTournaments(for: target.id)
                try Task.checkCancellation()

                season = target
                show(tournaments, keepingSelection: keepingSelection)
                isLoading = false
                await loadFinals()
            } catch {
                guard !Task.isCancelled else { return }
                isLoading = false
                // A failed refresh keeps showing what is already there.
                hasFailed = events.isEmpty || !keepingSelection
                if hasFailed { events = [] }
            }
        }
    }

    private func show(_ tournaments: [TournamentDTO], keepingSelection: Bool) {
        let previous = selectedID
        events = tournaments.filter { Self.isMainEvent($0.name) }.compactMap(Self.makeEvent)
        removeDuplicates()
        focusID = (events.first { $0.phase == .playing } ?? events.first { $0.phase == .upcoming })?.id
        if keepingSelection, events.contains(where: { $0.id == previous }) { return }
        selectedID = focusID ?? events.last?.id
    }

    /// Finals arrive one by one and fill the rack as they do.
    private func loadFinals() async {
        let missing = events.filter { $0.phase != .upcoming && $0.final == nil }.map(\.id)
        await withTaskGroup(of: (String, SeasonFinal?).self) { group in
            var queue = missing.makeIterator()
            func enqueue() {
                guard let id = queue.next() else { return }
                group.addTask { (id, await SeasonFinalStore.fetch(tournamentID: id)) }
            }
            for _ in 0..<4 { enqueue() }
            for await (id, final) in group {
                if Task.isCancelled { group.cancelAll(); return }
                if let final, let index = events.firstIndex(where: { $0.id == id }) {
                    events[index].final = final
                }
                enqueue()
            }
        }
        if !Task.isCancelled { removeDuplicates() }
    }

    /// Some past events exist twice in the backend, once without a final. When
    /// a twin over the same dates has the result, the empty one is left out;
    /// it can still be reached from the full list.
    private func removeDuplicates() {
        let decided = events.filter { $0.final != nil }
        events.removeAll { event in
            event.phase == .finished && event.final == nil && decided.contains {
                $0.name == event.name && $0.period.overlaps(event.period)
            }
        }
        if let selectedID, !events.contains(where: { $0.id == selectedID }) { self.selectedID = events.last?.id }
    }

    // MARK: Mapping

    /// Everything played for a title of its own: leaves out qualifying weeks
    /// and the Championship League's many group stages.
    static func isMainEvent(_ name: String) -> Bool {
        let lower = name.lowercased()
        return !TournamentClassifier.isQualifier(name)
            && !lower.contains("championship league")
            && !lower.contains("q school") && !lower.contains("q-school")
    }

    private static func makeEvent(_ tournament: TournamentDTO) -> SeasonEvent? {
        let parser = AppDateFormatter.parser("yyyy-MM-dd")
        guard let start = parser.date(from: tournament.startDate),
              let end = parser.date(from: tournament.endDate), start <= end else { return nil }

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let final = SeasonFinalStore.cached(tournamentID: tournament.id)
        let phase: SeasonEvent.Phase =
            final != nil || calendar.startOfDay(for: end) < today ? .finished
            : calendar.startOfDay(for: start) <= today ? .playing : .upcoming

        let names = names(for: tournament.name)
        let short = AppDateFormatter.display(AppDateFormatter.Template.dayShortMonth)
        return SeasonEvent(
            id: tournament.id,
            name: names.full,
            shortName: names.short,
            city: [tournament.city, tournament.country].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "),
            dates: "\(short.string(from: start)) – \(short.string(from: end))",
            startDay: String(calendar.component(.day, from: start)),
            daysToGo: calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: start)).day ?? 0,
            period: start...end,
            phase: phase,
            final: final
        )
    }

    /// The backend's names carry a sponsor and a year ("Johnstone's Paint
    /// Masters 2027"). Known events drop both; others only lose the year.
    static func names(for name: String) -> (full: String, short: String) {
        let lower = name.lowercased()
        if let known = knownEvents.first(where: { lower.contains($0.full.lowercased()) }) { return known }
        let plain = name.replacing(/\s+20\d\d$/, with: "")
        return (plain, plain)
    }

    /// Brand names, so not translated. "Masters" comes last: it is part of others.
    private static let knownEvents: [(full: String, short: String)] = [
        ("Champion of Champions", "Champions"), ("Shanghai Masters", "Shanghai"), ("German Masters", "German"),
        ("European Masters", "European"), ("Saudi Arabia Snooker Masters", "Saudi Arabia"),
        ("Northern Ireland Open", "N. Ireland"), ("International Championship", "International"),
        ("World Grand Prix", "Grand Prix"), ("Xi'an Grand Prix", "Xi'an"),
        ("Riyadh Season Snooker Championship", "Riyadh"), ("Players Championship", "Players"), ("Tour Championship", "Tour"),
        ("UK Championship", "UK"), ("World Championship", "World"), ("World Open", "World Open"),
        ("Shoot Out", "Shoot Out"), ("China Open", "China"), ("Wuhan Open", "Wuhan"), ("British Open", "British"),
        ("English Open", "English"), ("Scottish Open", "Scottish"), ("Welsh Open", "Welsh"),
        ("Shenzhen Open", "Shenzhen"), ("Masters", "Masters")
    ]
}

// MARK: - Finals

/// Finals of finished events. A played final never changes, so each one is
/// downloaded once and then read from disk.
enum SeasonFinalStore {
    private static let fileURL = URL.cachesDirectory.appending(path: "season-finals.json")
    private static var finals: [String: SeasonFinal] = {
        guard let data = try? Data(contentsOf: fileURL) else { return [:] }
        return (try? JSONDecoder().decode([String: SeasonFinal].self, from: data)) ?? [:]
    }()

    static func cached(tournamentID: String) -> SeasonFinal? { finals[tournamentID] }

    static func fetch(tournamentID: String) async -> SeasonFinal? {
        if let final = finals[tournamentID] { return final }
        guard let tournament = try? await SupabaseAPI.fetchTournamentWithMatches(tournamentId: tournamentID),
              let final = final(in: tournament.matches) else { return nil }
        finals[tournamentID] = final
        if let data = try? JSONEncoder().encode(finals) { try? data.write(to: fileURL, options: .atomic) }
        return final
    }

    private static func final(in matches: [MatchDTO]) -> SeasonFinal? {
        guard let match = matches.first(where: { $0.round.trimmingCharacters(in: .whitespaces).lowercased() == "final" }),
              ["completed", "finished"].contains(match.status.lowercased()),
              let home = match.homePlayerScore, let away = match.awayPlayerScore, home != away,
              let homePlayer = StagePlayer(id: match.homePlayerId, player: match.homePlayer),
              let awayPlayer = StagePlayer(id: match.awayPlayerId, player: match.awayPlayer) else { return nil }
        return home > away
            ? SeasonFinal(champion: homePlayer, runnerUp: awayPlayer, championScore: home, runnerUpScore: away)
            : SeasonFinal(champion: awayPlayer, runnerUp: homePlayer, championScore: away, runnerUpScore: home)
    }
}
