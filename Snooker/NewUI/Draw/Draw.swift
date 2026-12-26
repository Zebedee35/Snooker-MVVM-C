//
//  Draw.swift
//  Snooker
//
//  A knockout draw as a ring: first-round players around the edge, the final
//  in the middle. Built from the final outwards by following the players, not
//  the fixture numbers, because some events draw again after every round.
//

import Foundation

struct Draw {

    /// One segment of the ring. `match` is nil when the feed doesn't have it.
    struct Node {
        let match: MatchDTO?
        /// Seat of the player who came through, or nil while undecided.
        fileprivate(set) var winner: Int?
    }

    struct Round {
        let name: String
        let nodes: [Node]
    }

    /// Players in ring order; nil where the seat is not decided yet. Seats
    /// `2n` and `2n + 1` meet in the first round shown.
    let seats: [StagePlayer?]
    /// First round shown first, the final last. Each has half the nodes of the one before.
    let rounds: [Round]
    /// Rounds played before the ring starts, for events with bigger fields.
    private let earlier: [(name: String, matches: [MatchDTO])]

    var champion: Int? { rounds.last?.nodes.first?.winner }
    var hasEarlierRounds: Bool { !earlier.isEmpty }

    /// More faces than this can't be told apart on a phone.
    private static let maxSeats = 32
}

// MARK: - A player's path

extension Draw {

    struct Step {
        enum Kind {
            case played(opponent: StagePlayer?, score: Int, opponentScore: Int, won: Bool)
            case playing(opponent: StagePlayer?, score: Int, opponentScore: Int)
            case next(opponent: StagePlayer)
            /// Opponents still possible, in ring order.
            case open(candidates: [StagePlayer])
        }
        let round: String
        let date: Date?
        let match: MatchDTO?
        let kind: Kind
    }

    enum Outcome {
        case champion(wins: Int)
        case runnerUp
        case out(round: String)
        case playing
        case next(Date?)
        case waiting
    }

    /// Everything this player has played, then what may still lie ahead.
    func path(of seat: Int) -> [Step] {
        guard let player = seats[seat] else { return [] }
        var steps = earlier.flatMap { round in
            round.matches.filter { $0.has(player.id) }.map { Self.step($0, for: player.id, round: round.name) }
        }
        for (level, round) in rounds.enumerated() {
            let span = 2 << level, index = seat / span, node = round.nodes[index]
            if let match = node.match, match.has(player.id), match.opponent(of: player.id) != nil {
                steps.append(Self.step(match, for: player.id, round: round.name))
            } else if node.winner != seat {
                let half = span / 2, start = index * span + (seat % span < half ? half : 0)
                let candidates = (start..<start + half).filter { isAlive($0, before: level) }.compactMap { seats[$0] }
                steps.append(Step(round: round.name, date: node.match?.date, match: node.match, kind: .open(candidates: candidates)))
            }
            // Someone else came through here, so this is where the path ends.
            if let winner = node.winner, winner != seat { break }
        }
        return steps
    }

    func outcome(of seat: Int) -> Outcome {
        let path = path(of: seat)
        if champion == seat {
            return .champion(wins: path.filter { if case .played(_, _, _, true) = $0.kind { true } else { false } }.count)
        }
        for (level, round) in rounds.enumerated() {
            if let winner = round.nodes[seat / (2 << level)].winner, winner != seat {
                return level == rounds.count - 1 ? .runnerUp : .out(round: round.name)
            }
        }
        for step in path {
            switch step.kind {
            case .playing: return .playing
            case .next: return .next(step.date)
            case .open: return .waiting
            case .played: continue
            }
        }
        return .waiting
    }

    /// Whether this seat won every match before `level`, or still can.
    func isAlive(_ seat: Int, before level: Int) -> Bool {
        (0..<level).allSatisfy {
            guard let winner = rounds[$0].nodes[seat / (2 << $0)].winner else { return true }
            return winner == seat
        }
    }

    /// Who can still take each side of a match, in ring order.
    func contenders(for matchID: String) -> (home: [StagePlayer], away: [StagePlayer])? {
        for (level, round) in rounds.enumerated() {
            guard let index = round.nodes.firstIndex(where: { $0.match?.id == matchID }) else { continue }
            return contenders(level: level, index: index)
        }
        return nil
    }

    private func contenders(level: Int, index: Int) -> (home: [StagePlayer], away: [StagePlayer]) {
        let half = 1 << level, start = index * half * 2
        func alive(_ range: Range<Int>) -> [StagePlayer] {
            range.filter { isAlive($0, before: level) }.compactMap { seats[$0] }
        }
        return (alive(start..<start + half), alive(start + half..<start + half * 2))
    }

    /// Every round with its matches in draw order, those before the ring included.
    /// `namesContenders` is off for events that draw lots after each round.
    func allRounds(namesContenders: Bool) -> [DuelGroup] {
        let played = earlier.map { round in
            DuelGroup(id: round.name, bestOf: round.matches.lazy.compactMap(\.numberOfFrames).first, duels: round.matches.map { Duel(match: $0) })
        }
        return played + rounds.enumerated().map { level, round in
            let duels = round.nodes.enumerated().map { index, node in
                if let match = node.match { return Duel(match: match, draw: namesContenders ? self : nil) }
                let open = namesContenders ? contenders(level: level, index: index) : (home: [], away: [])
                func side(_ players: [StagePlayer]) -> DuelSide {
                    DuelSide(player: players.count == 1 ? players[0] : nil, candidates: players, score: 0)
                }
                return Duel(id: "\(round.name)-\(index)", date: nil, phase: .upcoming, home: side(open.home), away: side(open.away), lean: 0)
            }
            return DuelGroup(id: round.name, bestOf: round.nodes.lazy.compactMap { $0.match?.numberOfFrames }.first, duels: duels)
        }
    }

    private static func step(_ match: MatchDTO, for player: String, round: String) -> Step {
        let opponent = match.opponent(of: player)
        let isHome = match.homePlayerId == player
        let score = (isHome ? match.homePlayerScore : match.awayPlayerScore) ?? 0
        let other = (isHome ? match.awayPlayerScore : match.homePlayerScore) ?? 0
        let kind: Step.Kind
        if match.isDecided {
            kind = .played(opponent: opponent, score: score, opponentScore: other, won: score > other)
        } else if match.isUnderway {
            kind = .playing(opponent: opponent, score: score, opponentScore: other)
        } else if let opponent {
            kind = .next(opponent: opponent)
        } else {
            kind = .open(candidates: [])
        }
        return Step(round: round, date: match.date, match: match, kind: kind)
    }
}

// MARK: - Building

extension Draw {

    /// Nil when the matches don't form a knockout that can be drawn honestly;
    /// the classic bracket, which shows rounds side by side, handles those.
    init?(matches: [MatchDTO]) {
        let all = Self.rounds(in: matches)
        guard var first = all.indices.last else { return nil }

        // Rounds from the final back, for as long as each doubles the next.
        // One may be short of a match or two: the feed sometimes misses some.
        var levels: [(name: String, slots: [MatchDTO?])] = []
        let last = all[first]
        if last.matches.count > 1 {
            guard let future = Self.futureRounds(after: last, previous: all.dropLast().last) else { return nil }
            levels = future
        }
        levels.insert((last.name, last.matches), at: 0)
        while first > 0 {
            let previous = all[first - 1].matches, size = levels[0].slots.count
            guard previous.count > size, previous.count <= size * 2, size * 4 <= Self.maxSeats else { break }
            first -= 1
            levels.insert((all[first].name, previous), at: 0)
        }
        guard levels.count >= 3, levels[0].slots.count * 2 <= Self.maxSeats else { return nil }

        // Place every round so that a match's two feeders sit next to each other.
        var placed: [[Entry]] = [levels[levels.count - 1].slots.enumerated().map { Entry(match: $1, index: $0) }]
        for level in levels.indices.dropLast().reversed() {
            placed.insert(Self.feeders(of: placed[0], from: levels[level].slots), at: 0)
        }

        var seats: [StagePlayer?] = []
        for entry in placed[0] {
            // A match the feed misses still has a known winner: the player who
            // turned up in the next round.
            seats.append(entry.match.flatMap { StagePlayer(id: $0.homePlayerId, player: $0.homePlayer) } ?? (entry.match == nil ? entry.through : nil))
            seats.append(entry.match.flatMap { StagePlayer(id: $0.awayPlayerId, player: $0.awayPlayer) })
        }
        guard seats.compactMap({ $0 }).count * 2 >= seats.count else { return nil }

        rounds = placed.enumerated().map { level, entries in
            Round(name: levels[level].name, nodes: entries.enumerated().map { index, entry in
                let winner = entry.match?.winnerID ?? (entry.match == nil ? entry.through?.id : nil)
                let span = 2 << level
                let seat = winner.flatMap { id in (index * span..<(index + 1) * span).first { seats[$0]?.id == id } }
                return Node(match: entry.match, winner: seat)
            })
        }
        self.seats = seats
        earlier = all[..<first].map { ($0.name, $0.matches) }
    }

    private struct Entry {
        var match: MatchDTO?
        /// Position in the feed's own order, the fallback when players are unknown.
        var index: Int?
        /// Who came through, when known only from the following round.
        var through: StagePlayer?
    }

    private static func feeders(of parents: [Entry], from slots: [MatchDTO?]) -> [Entry] {
        var children = [Entry?](repeating: nil, count: parents.count * 2)
        var used = Set<Int>()

        for (position, parent) in parents.enumerated() {
            let sides: [StagePlayer?] = parent.match.map {
                [StagePlayer(id: $0.homePlayerId, player: $0.homePlayer), StagePlayer(id: $0.awayPlayerId, player: $0.awayPlayer)]
            } ?? [parent.through, nil]
            for (side, player) in sides.enumerated() {
                guard let player else { continue }
                if let index = slots.indices.first(where: { !used.contains($0) && slots[$0]?.has(player.id) == true }) {
                    used.insert(index)
                    children[position * 2 + side] = Entry(match: slots[index], index: index)
                } else {
                    children[position * 2 + side] = Entry(through: player)
                }
            }
        }
        // Undecided sides: first the fixture order, then whatever is left.
        for position in children.indices where children[position] == nil {
            guard let index = parents[position / 2].index else { continue }
            if let feeder = [index * 2, index * 2 + 1].first(where: { slots.indices.contains($0) && !used.contains($0) }) {
                used.insert(feeder)
                children[position] = Entry(match: slots[feeder], index: feeder)
            }
        }
        var rest = slots.indices.filter { !used.contains($0) }.makeIterator()
        return children.map { child in
            child ?? rest.next().map { Entry(match: slots[$0], index: $0) } ?? Entry()
        }
    }

    /// Rounds in playing order, without the empty twins some matches have.
    private static func rounds(in matches: [MatchDTO]) -> [(name: String, matches: [MatchDTO])] {
        var byRound: [String: [Int: MatchDTO]] = [:]
        for match in matches {
            guard let fixture = match.fixtureNumber else { continue }
            if let twin = byRound[match.round]?[fixture], twin.isDecided || twin.isUnderway { continue }
            byRound[match.round, default: [:]][fixture] = match
        }
        return byRound
            .sorted { ($0.value.keys.min() ?? 0) < ($1.value.keys.min() ?? 0) }
            .map { name, fixtures in (name, fixtures.sorted { $0.key < $1.key }.map(\.value)) }
    }

    /// Empty rounds up to the final, when the feed hasn't added them yet. Only
    /// if the latest round is surely complete; otherwise the ring would
    /// promise meetings that can't happen.
    private static func futureRounds(
        after round: (name: String, matches: [MatchDTO]),
        previous: (name: String, matches: [MatchDTO])?
    ) -> [(name: String, slots: [MatchDTO?])]? {
        let count = round.matches.count
        let fixtures = round.matches.compactMap(\.fixtureNumber)
        guard count & (count - 1) == 0, let low = fixtures.first, let high = fixtures.last, high - low == count - 1,
              !round.name.lowercased().contains("held"),
              // All played with nothing after it: an event without a final, like Q School.
              !round.matches.allSatisfy(\.isDecided) else { return nil }
        if let previous, previous.matches.count == count * 2 {
            let known = Set(previous.matches.flatMap { [$0.homePlayerId, $0.awayPlayerId] })
            let players = round.matches.flatMap { [$0.homePlayerId, $0.awayPlayerId] }.compactMap { $0 }
            guard players.allSatisfy(known.contains) else { return nil }
        }
        return sequence(first: count / 2) { $0 > 1 ? $0 / 2 : nil }.map { size in
            let name = switch size {
            case 1: "Final"
            case 2: "Semi Finals"
            case 4: "Quarter Finals"
            default: "Last \(size * 2)"
            }
            return (name, [MatchDTO?](repeating: nil, count: size))
        }
    }
}

// MARK: - Match helpers

private extension MatchDTO {
    var isDecided: Bool {
        ["completed", "finished"].contains(status.lowercased()) && homePlayerScore != awayPlayerScore
    }

    var isUnderway: Bool { ["live", "break", "suspended"].contains(status.lowercased()) }

    var winnerID: String? {
        guard isDecided else { return nil }
        return (homePlayerScore ?? 0) > (awayPlayerScore ?? 0) ? homePlayerId : awayPlayerId
    }

    var date: Date? { startDateTime.flatMap { try? Date($0, strategy: .iso8601) } }

    func has(_ player: String) -> Bool { homePlayerId == player || awayPlayerId == player }

    func opponent(of player: String) -> StagePlayer? {
        homePlayerId == player
            ? StagePlayer(id: awayPlayerId, player: awayPlayer)
            : StagePlayer(id: homePlayerId, player: homePlayer)
    }
}
