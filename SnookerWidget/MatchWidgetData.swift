//
//  MatchWidgetData.swift
//  SnookerWidget
//
//  Which match the Home Screen widget shows, and when it looks again.
//

import Foundation
import WidgetKit

struct MatchEntry: TimelineEntry {
    let date: Date
    /// Nil when there is nothing to show: no connection yet, or the app was never opened.
    let match: FeaturedMatch?
}

struct FeaturedMatch {
    let duel: Duel
    let round: String
    let tournament: String
    /// Other matches of the same day, soonest first.
    let others: [Duel]
    /// When the scores were read.
    let asOf: Date

    /// Play in progress, then what comes next, then the last result.
    init?(tournament: TournamentWithMatchesDTO?, live: [MatchDTO], now: Date) {
        asOf = now
        let days = tournament.map { MatchDay.days(of: $0.matches, draw: Draw(matches: $0.matches), now: now) } ?? []
        let name = tournament.map { EventName.names(for: $0.name).full } ?? ""

        if let match = live.first(where: { Duel.Phase(status: $0.status) == .live }) ?? live.first(where: { Duel(match: $0).isPlaying }) {
            duel = Duel(match: match)
            round = match.round
            self.tournament = match.tournamentName.map { EventName.names(for: $0).full } ?? name
            others = live.filter { $0.id != match.id }.map { Duel(match: $0) }.filter { $0.isPlaying }
                + Self.rest(of: days.first { $0.phase == .today }, without: Set(live.map(\.id)))
            return
        }

        let all = days.flatMap { day in day.groups.flatMap { group in group.duels.map { (day: day, round: group.id, duel: $0) } } }
        // Play often starts late, so a match stays "next" for a while after its time.
        let next = all.filter { $0.duel.phase == .upcoming && ($0.duel.date ?? .distantPast) > now.addingTimeInterval(-5400) }
            .min { ($0.duel.date ?? .distantFuture) < ($1.duel.date ?? .distantFuture) }
        let playing = all.first { $0.duel.phase == .live } ?? all.first { $0.duel.isPlaying }
        let last = all.filter { $0.duel.phase == .finished }.max { ($0.duel.date ?? .distantPast) < ($1.duel.date ?? .distantPast) }
        guard let pick = playing ?? next ?? last else { return nil }
        duel = pick.duel
        round = pick.round
        self.tournament = name
        others = Self.rest(of: pick.day, without: [pick.duel.id])
    }

    private static func rest(of day: MatchDay?, without shown: Set<String>) -> [Duel] {
        (day?.duels ?? []).filter { !shown.contains($0.id) }
            .sorted { (($0.phase == .finished ? 1 : 0), $0.date ?? .distantFuture) < (($1.phase == .finished ? 1 : 0), $1.date ?? .distantFuture) }
    }

    /// Everyone the largest widget shows.
    var players: [StagePlayer] {
        ([duel] + others.prefix(4)).flatMap { [$0.home.player, $0.away.player] }.compactMap { $0 }
    }

    /// The system decides the exact moment; this only says when looking is worth it.
    func nextLook(after now: Date) -> Date {
        if duel.isPlaying { return now.addingTimeInterval(15 * 60) }
        guard duel.phase == .upcoming, let start = duel.date else { return now.addingTimeInterval(6 * 3600) }
        if start <= now { return now.addingTimeInterval(15 * 60) }
        return min(start.addingTimeInterval(5 * 60), now.addingTimeInterval(6 * 3600))
    }
}

extension Duel {
    var isPlaying: Bool {
        switch phase {
        case .live, .paused: true
        case .upcoming, .finished: false
        }
    }
}

struct MatchProvider: TimelineProvider {

    func placeholder(in context: Context) -> MatchEntry { MatchEntry(date: .now, match: .sample) }

    func getSnapshot(in context: Context, completion: @escaping (MatchEntry) -> Void) {
        adoptAppLanguage()
        Task {
            let match = await Self.load()
            // The gallery always shows a match, even before the app was opened.
            completion(MatchEntry(date: .now, match: match ?? (context.isPreview ? .sample : nil)))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MatchEntry>) -> Void) {
        adoptAppLanguage()
        Task {
            let now = Date()
            guard let match = await Self.load() else {
                completion(Timeline(entries: [MatchEntry(date: now, match: nil)], policy: .after(now.addingTimeInterval(30 * 60))))
                return
            }
            // "Tomorrow" becomes "today" at midnight without another download.
            let midnight = Calendar.current.nextDate(after: now, matching: DateComponents(hour: 0), matchingPolicy: .nextTime)
            let entries = [now, midnight].compactMap { $0 }.map { MatchEntry(date: $0, match: match) }
            // Portraits that didn't arrive are worth another try before long.
            let lacksFaces = match.players.contains { $0.photoURL != nil && !FaceStore.hasImage(of: $0.fullName) }
            let next = match.nextLook(after: now)
            completion(Timeline(entries: entries, policy: .after(lacksFaces ? min(next, now.addingTimeInterval(20 * 60)) : next)))
        }
    }

    private static func load() async -> FeaturedMatch? {
        async let live: [MatchDTO]?? = fetch("get_live_matches")
        async let tournament: TournamentWithMatchesDTO? = fetch("get_tournament_with_matches")
        guard let match = FeaturedMatch(tournament: await tournament, live: (await live ?? nil) ?? [], now: Date()) else { return nil }
        await withTaskGroup(of: Void.self) { group in
            for player in match.players {
                group.addTask { await FaceStore.save(player.photoURL, of: player.fullName) }
            }
        }
        return match
    }

    /// Plain REST: the Supabase package would cost the extension too much memory.
    private static func fetch<T: Decodable>(_ function: String) async -> T? {
        guard let backend = SharedStore.backend else { return nil }
        var request = URLRequest(url: backend.url.appending(path: "rest/v1/rpc/\(function)"), timeoutInterval: 15)
        request.setValue(backend.key, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(backend.key)", forHTTPHeaderField: "Authorization")
        // The tournament arrives as one row, not as a list of one.
        if function == "get_tournament_with_matches" {
            request.setValue("application/vnd.pgrst.object+json", forHTTPHeaderField: "Accept")
        }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? decoder.decode(T.self, from: data)
    }
}

extension FeaturedMatch {
    /// For the widget gallery and while the first load runs.
    static var sample: FeaturedMatch? {
        func player(_ first: String, _ last: String, _ country: String) -> PlayerDTO {
            PlayerDTO(firstName: first, surname: last, country: country, countryCode: nil, dob: nil, turnedPro: nil, photoUrl: nil, rank: nil)
        }
        let start = Calendar.current.date(bySettingHour: 20, minute: 0, second: 0, of: Date()) ?? Date()
        let match = MatchDTO(id: "sample", round: "Final", status: "Scheduled", numberOfFrames: 19,
                             startDateTime: start.ISO8601Format(), homePlayerId: nil, awayPlayerId: nil, homePlayerScore: nil, awayPlayerScore: nil,
                             homePlayer: player("Judd", "Trump", "ENG"), awayPlayer: player("John", "Higgins", "SCT"), frames: nil)
        let event = TournamentWithMatchesDTO(id: "sample", name: "Masters", season: 0, startDate: "", endDate: "",
                                             city: nil, venue: nil, country: nil, matches: [match])
        return FeaturedMatch(tournament: event, live: [], now: start.addingTimeInterval(-60))
    }
}
