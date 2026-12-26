//
//  MatchDay.swift
//  Snooker
//
//  A tournament cut into the days it is played on. Built from the raw matches;
//  the draw supplies who can still turn up in matches that aren't decided yet.
//

import Foundation

struct DuelSide: Equatable {
    fileprivate(set) var player: StagePlayer?
    /// Everyone who can still take this side while `player` is unknown.
    let candidates: [StagePlayer]
    let score: Int
}

struct Duel: Identifiable, Equatable {
    enum Phase: Equatable { case upcoming, live, paused(String), finished }

    let id: String
    let date: Date?
    let phase: Phase
    let home: DuelSide
    let away: DuelSide
    /// Who is ahead, from -1 (away) to 1 (home), as a share of the frames needed to win.
    let lean: Double

    init(id: String, date: Date?, phase: Phase, home: DuelSide, away: DuelSide, lean: Double) {
        var home = home, away = away
        (home.player, away.player) = StagePlayer.opponents(home.player, away.player)
        self.id = id
        self.date = date
        self.phase = phase
        self.home = home
        self.away = away
        self.lean = lean
    }

    var isUndecided: Bool { home.player == nil && away.player == nil }
    var showsScore: Bool { phase != .upcoming }

    func hasLost(_ side: DuelSide) -> Bool {
        phase == .finished && side.score < max(home.score, away.score)
    }
}

struct DuelGroup: Identifiable, Equatable {
    /// The round as the backend names it.
    let id: String
    let bestOf: Int?
    let duels: [Duel]
}

struct MatchDay: Identifiable, Equatable {
    enum Phase { case past, today, ahead }

    /// Midnight of the day, in the user's time zone.
    let id: Date
    let phase: Phase
    let groups: [DuelGroup]

    var duels: [Duel] { groups.flatMap(\.duels) }
    var isLive: Bool { duels.contains { $0.phase == .live } }
}

// MARK: - Building

extension MatchDay {

    static func days(
        of matches: [MatchDTO],
        draw: Draw?,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [MatchDay] {
        let matches = withoutEmptyTwins(matches)
        let today = calendar.startOfDay(for: now)

        var byDay: [Date: [MatchDTO]] = [:]
        var undated: [MatchDTO] = []
        for match in matches {
            if let date = match.stageDate {
                byDay[calendar.startOfDay(for: date), default: []].append(match)
            } else {
                undated.append(match)
            }
        }
        // Without a date a match joins the rest of its round, or the last day.
        for match in undated {
            let sameRound = byDay.filter { $0.value.contains { $0.round == match.round } }.keys.max()
            byDay[sameRound ?? byDay.keys.max() ?? today, default: []].append(match)
        }

        return byDay.keys.sorted().map { day in
            let phase: Phase = day < today ? .past : day == today ? .today : .ahead
            return MatchDay(id: day, phase: phase, groups: groups(of: byDay[day] ?? [], isToday: phase == .today, draw: draw))
        }
    }

    /// The day worth opening on: play in progress, today, what comes next, or
    /// for a finished tournament the final.
    static func opening(in days: [MatchDay]) -> MatchDay? {
        days.first(where: \.isLive) ?? days.first { $0.phase != .past } ?? days.last
    }

    private static func groups(of matches: [MatchDTO], isToday: Bool, draw: Draw?) -> [DuelGroup] {
        // Today leads with what is on the table, then what is still to come.
        func rank(_ duel: Duel) -> Int {
            guard isToday else { return 0 }
            return switch duel.phase {
            case .live: 0
            case .paused: 1
            case .upcoming: 2
            case .finished: 3
            }
        }
        func order(_ a: Duel, _ b: Duel) -> Bool {
            (rank(a), a.date ?? .distantFuture, a.id) < (rank(b), b.date ?? .distantFuture, b.id)
        }
        return Dictionary(grouping: matches, by: \.round)
            .map { round, matches in
                DuelGroup(id: round, bestOf: matches.lazy.compactMap(\.numberOfFrames).first,
                          duels: matches.map { Duel(match: $0, draw: draw) }.sorted(by: order))
            }
            .sorted { a, b in
                guard let first = a.duels.first, let second = b.duels.first else { return false }
                return order(first, second)
            }
    }

    /// Some matches exist twice in the backend, one of them never filled in.
    private static func withoutEmptyTwins(_ matches: [MatchDTO]) -> [MatchDTO] {
        struct Slot: Hashable { let round: String, fixture: Int }
        func substance(_ match: MatchDTO) -> Int {
            match.stagePhase != .upcoming ? 3 : [match.homePlayer, match.awayPlayer].filter { $0.firstName?.isEmpty == false }.count
        }
        var best: [Slot: MatchDTO] = [:]
        for match in matches {
            guard let fixture = match.fixtureNumber else { continue }
            let slot = Slot(round: match.round, fixture: fixture)
            if best[slot].map({ substance($0) < substance(match) }) ?? true { best[slot] = match }
        }
        return matches.filter { match in
            // Only something never played can be an empty copy.
            guard match.stagePhase == .upcoming, let fixture = match.fixtureNumber else { return true }
            return best[Slot(round: match.round, fixture: fixture)]?.id == match.id
        }
    }
}

extension Duel {
    init(match: MatchDTO, draw: Draw? = nil) {
        let contenders = draw?.contenders(for: match.id)
        func side(_ id: String?, _ dto: PlayerDTO, _ score: Int?, _ open: [StagePlayer]?) -> DuelSide {
            let known = StagePlayer(id: id, player: dto)
            let candidates = known == nil ? open ?? [] : []
            // One candidate left means they are through; the feed just hasn't said so yet.
            return DuelSide(player: known ?? (candidates.count == 1 ? candidates[0] : nil), candidates: candidates, score: score ?? 0)
        }
        let phase = match.stagePhase
        let home = side(match.homePlayerId, match.homePlayer, match.homePlayerScore, contenders?.home)
        let away = side(match.awayPlayerId, match.awayPlayer, match.awayPlayerScore, contenders?.away)
        let needed = match.numberOfFrames.map { $0 / 2 + 1 } ?? max(4, home.score, away.score)
        self.init(id: match.id, date: match.stageDate, phase: phase, home: home, away: away,
                  lean: needed > 0 && phase != .upcoming ? min(1, max(-1, Double(home.score - away.score) / Double(needed))) : 0)
    }
}

private extension MatchDTO {
    var stageDate: Date? { startDateTime.flatMap { try? Date($0, strategy: .iso8601) } }

    var stagePhase: Duel.Phase { Duel.Phase(status: status) }
}

extension Duel.Phase {
    /// From the status as the backend names it.
    init(status: String) {
        self = switch status.lowercased() {
        case "live": .live
        case "break": .paused(L10n.MatchStatus.onBreak)
        case "suspended": .paused(L10n.MatchStatus.suspended)
        case "completed", "finished": .finished
        default: .upcoming
        }
    }
}
