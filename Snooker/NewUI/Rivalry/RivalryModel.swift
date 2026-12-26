//
//  RivalryModel.swift
//  Snooker
//
//  Everything two players have played against each other.
//

import Foundation
import Observation

struct Rivalry {

    struct Meeting: Identifiable {
        let match: HeadToHeadDTO
        let tournament: String
        let round: String
        let date: String
        let home: Int
        let away: Int
        /// Nil for a match that ended level.
        let winner: StorySide?
        var id: String { match.matchId }
    }

    /// One thing counted for both.
    struct Tally: Identifiable {
        let id: String
        let home: Int
        let away: Int
    }

    /// Oldest first.
    let meetings: [Meeting]
    let wins: StoryScore
    let tallies: [Tally]

    /// `homeID` is whoever stands on the left, whichever side they had in a match.
    init(matches: [HeadToHeadDTO], homeID: String) {
        let played = matches
            .filter { ["completed", "finished"].contains($0.status.lowercased()) }
            .sorted { ($0.startDateTime ?? "") < ($1.startDateTime ?? "") }
            .map { match -> Meeting in
                let isSameWay = match.homePlayerId == homeID
                let home = (isSameWay ? match.homePlayerScore : match.awayPlayerScore) ?? 0
                let away = (isSameWay ? match.awayPlayerScore : match.homePlayerScore) ?? 0
                let day = match.startDateTime.flatMap { try? Date($0, strategy: .iso8601) }
                let name = match.tournamentName
                return Meeting(
                    match: match,
                    tournament: TournamentClassifier.isQualifier(name) ? name : EventName.names(for: name).full,
                    round: RoundName.localized(match.round),
                    date: day.map { AppDateFormatter.display("MMMy").string(from: $0) } ?? "\(match.tournamentSeason)",
                    home: home, away: away, winner: home == away ? nil : home > away ? .home : .away
                )
            }

        meetings = played

        func count(_ side: StorySide, where isCounted: (Meeting) -> Bool) -> Int { played.count { $0.winner == side && isCounted($0) } }
        wins = StoryScore(home: count(.home) { _ in true }, away: count(.away) { _ in true })

        let isFinal: (Meeting) -> Bool = { $0.match.round.trimmingCharacters(in: .whitespaces).lowercased() == "final" }
        // Won by a single frame: the last one possible decided it.
        let isDecider: (Meeting) -> Bool = { abs($0.home - $0.away) == 1 }
        tallies = [
            Tally(id: L10n.MatchDetail.frames, home: played.reduce(0) { $0 + $1.home }, away: played.reduce(0) { $0 + $1.away }),
            Tally(id: L10n.Rivalry.deciders, home: count(.home, where: isDecider), away: count(.away, where: isDecider)),
            Tally(id: L10n.Rivalry.finals, home: count(.home, where: isFinal), away: count(.away, where: isFinal))
        ].filter { $0.home + $0.away > 0 }
    }
}

@Observable
final class RivalryModel {

    let home: StagePlayer
    let away: StagePlayer
    private(set) var rivalry: Rivalry?
    private(set) var hasFailed = false

    @ObservationIgnored private let service: HeadToHeadServiceProtocol
    @ObservationIgnored private let header: HeadToHeadHeaderPresentation

    /// Nil unless both players are known.
    init?(header: HeadToHeadHeaderPresentation, service: HeadToHeadServiceProtocol = HeadToHeadService()) {
        guard !header.player1Id.isEmpty, !header.player2Id.isEmpty,
              let home = StagePlayer(id: header.player1Id, first: header.player1Name, last: header.player1Surname,
                                     flag: header.player1Flag, photoURL: header.player1PhotoUrl),
              let away = StagePlayer(id: header.player2Id, first: header.player2Name, last: header.player2Surname,
                                     flag: header.player2Flag, photoURL: header.player2PhotoUrl) else { return nil }
        self.header = header
        let pair = StagePlayer.opponents(home, away)
        self.home = pair.home ?? home
        self.away = pair.away ?? away
        self.service = service
    }

    func load() async {
        guard rivalry == nil else { return }
        hasFailed = false
        do {
            let matches = try await service.fetchHeadToHead(player1Id: home.id, player2Id: away.id)
            guard !Task.isCancelled else { return }
            rivalry = Rivalry(matches: matches, homeID: home.id)
        } catch {
            if !Task.isCancelled { hasFailed = true }
        }
    }

    /// From -1 (away) to 1 (home), by matches won.
    var lean: Double {
        guard let wins = rivalry?.wins, wins.home + wins.away > 0 else { return 0 }
        return Double(wins.home - wins.away) / Double(wins.home + wins.away)
    }

    var sentence: String {
        guard let rivalry else { return " " }
        if rivalry.meetings.isEmpty { return L10n.MatchStory.noMeetings }
        let wins = rivalry.wins
        if wins.home == wins.away { return L10n.MatchStory.rivalryLevel("\(wins.home)–\(wins.away)") }
        let leader: StorySide = wins.home > wins.away ? .home : .away
        return L10n.MatchStory.ahead((leader == .home ? home : away).familyName, "\(wins[leader])–\(wins[leader.other])")
    }

    /// The match list knows more about a player than the header does.
    func details(of side: StorySide) -> PlayerDetailPresentation {
        let id = (side == .home ? home : away).id
        let known = rivalry?.meetings.last.flatMap { $0.match.homePlayerId == id ? $0.match.homePlayer : $0.match.awayPlayer }
        return PlayerDetailPresentation(
            playerId: id,
            firstName: side == .home ? header.player1Name : header.player2Name,
            surname: side == .home ? header.player1Surname : header.player2Surname,
            photoUrl: side == .home ? header.player1PhotoUrl : header.player2PhotoUrl,
            flagEmoji: side == .home ? header.player1Flag : header.player2Flag,
            country: known?.country, rank: known?.rank, dob: known?.dob, turnedPro: known?.turnedPro
        )
    }
}
