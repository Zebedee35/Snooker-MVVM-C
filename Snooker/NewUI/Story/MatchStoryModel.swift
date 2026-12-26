//
//  MatchStoryModel.swift
//  Snooker
//
//  A match told row by row. Before it starts, the rows are the earlier matches
//  between the two; from then on they are its frames.
//

import Foundation
import Observation

struct StoryRow: Identifiable, Equatable {
    let id: String
    /// Between the bars: the frame's number, or the year of a meeting.
    let label: String
    let home: Int
    let away: Int
    let homeBreak: Int
    let awayBreak: Int
    /// Nil for a frame still being played.
    let winner: StorySide?
    let score: StoryScore
    let title: String
    let detail: String

    func points(_ side: StorySide) -> Int { side == .home ? home : away }
    func best(_ side: StorySide) -> Int { side == .home ? homeBreak : awayBreak }
}

@Observable
final class MatchStoryModel {

    let home: StagePlayer?
    let away: StagePlayer?
    let tournament: String
    let round: String
    let date: Date?

    private(set) var phase: Duel.Phase
    private(set) var score: StoryScore
    private(set) var rows: [StoryRow] = []
    private(set) var hasLoaded = false
    private(set) var hasFailed = false
    /// The row being read; nil shows how things stand.
    var cursor: Int?
    private(set) var isTelling = false
    /// Rows revealed so far while the page opens.
    private(set) var opening: Int?

    @ObservationIgnored private let matchID: String
    @ObservationIgnored private let bestOf: Int?
    @ObservationIgnored private var frames: [MatchDetailFrame]
    @ObservationIgnored private var following: Task<Void, Never>?
    @ObservationIgnored private var telling: Task<Void, Never>?

    private static let shownMeetings = 20

    init(match: MatchDetailPresentation) {
        matchID = match.matchId
        bestOf = match.numberOfFrames
        // Undecided players arrive under a placeholder name, without an id.
        func player(_ id: String, _ first: String, _ last: String, _ flag: String?, _ photo: String?) -> StagePlayer? {
            id.isEmpty ? nil : StagePlayer(id: id, first: first, last: last, flag: flag, photoURL: photo)
        }
        let pair = StagePlayer.opponents(
            player(match.homePlayerId, match.homePlayerName, match.homePlayerSurname, match.homePlayerFlag, match.homePlayerPhotoUrl),
            player(match.awayPlayerId, match.awayPlayerName, match.awayPlayerSurname, match.awayPlayerFlag, match.awayPlayerPhotoUrl)
        )
        home = pair.home
        away = pair.away
        tournament = match.tournamentName.map { TournamentClassifier.isQualifier($0) ? $0 : SeasonHubViewModel.names(for: $0).full } ?? ""
        round = RoundName.localized(match.round)
        date = match.startDateTime.flatMap { try? Date($0, strategy: .iso8601) }
        phase = Duel.Phase(status: match.status)
        score = StoryScore(home: match.homePlayerScore, away: match.awayPlayerScore)
        frames = match.frames
        if !frames.isEmpty, phase != .upcoming {
            rebuild()
            hasLoaded = true
        }
    }

    // MARK: What to show

    var isUpcoming: Bool { phase == .upcoming }
    var isInPlay: Bool { phase != .upcoming && phase != .finished }

    /// The row the page describes. Before the match nothing is picked until it's touched.
    var shownIndex: Int? {
        if let opening { return min(opening, rows.count - 1) }
        if let cursor, rows.indices.contains(cursor) { return cursor }
        return isUpcoming || rows.isEmpty ? nil : rows.count - 1
    }

    /// Rows up to here have happened.
    var reached: Int { shownIndex ?? rows.count - 1 }

    var shownScore: StoryScore {
        shownIndex.map { rows[$0].score } ?? (isUpcoming ? rows.last?.score : nil) ?? score
    }

    var title: String {
        if let shownIndex { return rows[shownIndex].title }
        guard isUpcoming else { return Self.sentence(for: .won(score.home >= score.away ? .home : .away, max(score.home, score.away), min(score.home, score.away)), frame: 0, home: home, away: away, isFinished: phase == .finished) }
        guard let home, let away else { return L10n.MatchStory.opponentUnknown }
        guard let standing = rows.last?.score else { return hasLoaded ? L10n.MatchStory.noMeetings : " " }
        if standing.home == standing.away { return L10n.MatchStory.rivalryLevel("\(standing.home)–\(standing.away)") }
        let leader: StorySide = standing.home > standing.away ? .home : .away
        return L10n.MatchStory.ahead((leader == .home ? home : away).familyName, "\(standing[leader])–\(standing[leader.other])")
    }

    var detail: String { shownIndex.map { rows[$0].detail } ?? " " }

    /// Who the last frames went to, from -1 (away) to 1 (home).
    var momentum: Double {
        let widest = Double(rows.map { max($0.home, $0.away) }.max() ?? 1)
        guard widest > 0, reached >= 0 else { return 0 }
        let sum = rows.prefix(reached + 1).reduce(0.0) { $0 * 0.6 + Double($1.home - $1.away) / widest }
        return min(1, max(-1, sum))
    }

    // MARK: Telling

    /// Fills the rows in quickly the first time they are seen.
    func open(animated: Bool) async {
        guard animated, phase == .finished, rows.count > 1, cursor == nil else { return }
        let pause = min(0.11, 1.5 / Double(rows.count))
        for index in rows.indices {
            guard cursor == nil, !isTelling else { break }
            opening = index
            try? await Task.sleep(for: .seconds(pause))
            if Task.isCancelled { break }
        }
        opening = nil
    }

    func toggleTelling() {
        if isTelling { return stopTelling() }
        guard !rows.isEmpty else { return }
        opening = nil
        // From where the reader is, or from the start once the end is reached.
        var index = cursor.flatMap { $0 < rows.count - 1 ? $0 : nil } ?? 0
        isTelling = true
        telling = Task {
            while !Task.isCancelled, index < rows.count {
                cursor = index
                index += 1
                try? await Task.sleep(for: .seconds(1.7))
            }
            guard !Task.isCancelled else { return }
            isTelling = false
            cursor = nil
        }
    }

    func stopTelling() {
        telling?.cancel()
        telling = nil
        isTelling = false
    }

    func read(_ index: Int) {
        stopTelling()
        opening = nil
        cursor = min(rows.count - 1, max(0, index))
    }

    // MARK: Loading

    /// Loads what is missing and, during the match, keeps it current.
    func startFollowing() {
        following?.cancel()
        following = Task { [weak self] in
            while !Task.isCancelled {
                await self?.load()
                guard let pause = self?.pauseBetweenLoads else { return }
                try? await Task.sleep(for: pause)
            }
        }
    }

    func stopFollowing() {
        following?.cancel()
        following = nil
        stopTelling()
    }

    /// Nil when nothing will change any more.
    private var pauseBetweenLoads: Duration? {
        if hasFailed { return .seconds(30) }
        if isInPlay { return .seconds(20) }
        guard isUpcoming, let date, date.timeIntervalSinceNow < 900 else { return nil }
        return .seconds(60)
    }

    func retry() {
        hasFailed = false
        startFollowing()
    }

    private func load() async {
        do {
            if isInPlay || (isUpcoming && (date ?? .distantFuture) < Date()) { try await loadLive() }
            if isUpcoming {
                if !hasLoaded { try await loadMeetings() }
            } else if frames.isEmpty {
                frames = try await SupabaseAPI.fetchMatchFrames(matchId: matchID).map(MatchDetailFrame.init(dto:))
                try Task.checkCancellation()
                rebuild()
            }
            hasLoaded = true
            hasFailed = false
        } catch {
            guard !Task.isCancelled else { return }
            // What is already on the page stays there.
            hasFailed = !hasLoaded
        }
    }

    private func loadLive() async throws {
        let live = try await SupabaseAPI.fetchLiveMatches().first { $0.id == matchID }
        try Task.checkCancellation()
        if let live {
            let started = isUpcoming && Duel.Phase(status: live.status) != .upcoming
            phase = Duel.Phase(status: live.status)
            guard !isUpcoming else { return }
            if started { cursor = nil }
            score = StoryScore(home: live.homePlayerScore ?? score.home, away: live.awayPlayerScore ?? score.away)
            if let latest = live.frames, !latest.isEmpty { frames = latest.map(MatchDetailFrame.init(dto:)) }
        } else if isInPlay {
            // Gone from the live list: over, once somebody has enough frames.
            let latest = try await SupabaseAPI.fetchMatchFrames(matchId: matchID).map(MatchDetailFrame.init(dto:))
            try Task.checkCancellation()
            guard !latest.isEmpty else { return }
            frames = latest
            let won = StoryScore(home: latest.filter(\.homeWon).count, away: latest.filter(\.awayWon).count)
            if let bestOf, bestOf % 2 == 1, max(won.home, won.away) == bestOf / 2 + 1 {
                score = won
                phase = .finished
            }
        } else {
            return
        }
        rebuild()
    }

    private func loadMeetings() async throws {
        guard let home, let away else { return }
        let meetings = try await SupabaseAPI.fetchHeadToHead(player1Id: home.id, player2Id: away.id)
        try Task.checkCancellation()
        var standing = StoryScore()
        let all = meetings
            .filter { $0.matchId != matchID && ["completed", "finished"].contains($0.status.lowercased()) }
            .sorted { ($0.startDateTime ?? "") < ($1.startDateTime ?? "") }
            .map { meeting -> StoryRow in
                let isSameWay = meeting.homePlayerId == home.id
                let first = (isSameWay ? meeting.homePlayerScore : meeting.awayPlayerScore) ?? 0
                let second = (isSameWay ? meeting.awayPlayerScore : meeting.homePlayerScore) ?? 0
                let winner: StorySide? = first == second ? nil : first > second ? .home : .away
                if let winner { standing[winner] += 1 }
                let day = meeting.startDateTime.flatMap { try? Date($0, strategy: .iso8601) }
                let name = SeasonHubViewModel.names(for: meeting.tournamentName).full
                return StoryRow(
                    id: meeting.matchId,
                    label: day.map { AppDateFormatter.display(AppDateFormatter.Template.year).string(from: $0) } ?? "\(meeting.tournamentSeason)",
                    home: first, away: second, homeBreak: 0, awayBreak: 0, winner: winner, score: standing,
                    title: Self.sentence(for: winner.map { .won($0, max(first, second), min(first, second)) } ?? .endedLevel,
                                         frame: 0, home: home, away: away, isFinished: true),
                    detail: "\(name) · \(RoundName.localized(meeting.round))"
                )
            }
        rows = Array(all.suffix(Self.shownMeetings))
    }

    // MARK: Building

    private func rebuild() {
        let story = frames.sorted { $0.frameNumber < $1.frameNumber }.map {
            StoryFrame(number: $0.frameNumber, home: $0.homePoints, away: $0.awayPoints, homeBreak: $0.homeBreak, awayBreak: $0.awayBreak)
        }
        rows = StoryTeller.steps(frames: story, final: score, bestOf: bestOf, isFinished: phase == .finished).map { step in
            let frame = L10n.LiveStage.frame(step.frame.number)
            let best = step.winner.map(step.frame.best) ?? 0
            return StoryRow(
                id: "\(step.frame.number)", label: "\(step.frame.number)",
                home: step.frame.home, away: step.frame.away, homeBreak: step.frame.homeBreak, awayBreak: step.frame.awayBreak,
                winner: step.winner, score: step.score,
                title: Self.sentence(for: step.beat, frame: step.frame.number, home: home, away: away, isFinished: phase == .finished),
                detail: step.beat == .inPlay ? "\(step.frame.home) – \(step.frame.away)"
                    : best > 0 ? "\(frame) · \(L10n.Live.currentBreak(best))" : frame
            )
        }
        if let cursor, cursor >= rows.count { self.cursor = nil }
    }

    private static func sentence(for beat: StoryBeat, frame: Int, home: StagePlayer?, away: StagePlayer?, isFinished: Bool) -> String {
        typealias Text = L10n.MatchStory
        func name(_ side: StorySide) -> String { (side == .home ? home : away)?.familyName ?? L10n.Common.tbd }
        switch beat {
        case .won(let side, let own, let theirs):
            // Used without frames too, where the match may still be going on.
            if !isFinished, own == theirs { return Text.levelled(name(side), "\(own)–\(theirs)") }
            return isFinished ? Text.won(name(side), "\(own)–\(theirs)") : Text.ahead(name(side), "\(own)–\(theirs)")
        case .wonWithoutLoss(let side): return Text.wonWithoutLoss(name(side))
        case .wonFromBehind(let side, let high, let low): return Text.wonFromBehind(name(side), "\(high)–\(low)")
        case .wonDecider(let side): return Text.wonDecider(name(side))
        case .endedLevel: return Text.endedLevel
        case .maximum(let side): return Text.maximum(name(side))
        case .opened(let side): return Text.opened(name(side))
        case .openedWithCentury(let side, let points): return Text.openedWithCentury(name(side), points)
        case .allSquare: return Text.allSquare
        case .stayedIn(let side): return Text.stayedIn(name(side))
        case .oneAway(let side): return Text.oneAway(name(side))
        case .levelled(let side, let frames): return Text.levelled(name(side), "\(frames)–\(frames)")
        case .century(let side, let points): return Text.century(name(side), points)
        case .endedRun(let side, let frames): return Text.endedRun(name(side), frames)
        case .run(let side, let frames): return Text.run(name(side), frames)
        case .shutOut(let side): return Text.shutOut(name(side))
        case .close(let side, let points): return Text.close(name(side), points)
        case .firstLead(let side): return Text.firstLead(name(side))
        case .aheadAgain(let side): return Text.aheadAgain(name(side))
        case .pulledBack(let side, let own, let theirs): return Text.pulledBack(name(side), "\(own)–\(theirs)")
        case .ahead(let side, let own, let theirs): return Text.ahead(name(side), "\(own)–\(theirs)")
        case .inPlay: return Text.inPlay(frame)
        case .unknown: return L10n.LiveStage.frame(frame)
        }
    }
}
