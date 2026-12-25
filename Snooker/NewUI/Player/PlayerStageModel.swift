//
//  PlayerStageModel.swift
//  Snooker
//

import Foundation
import Observation

/// One player's way through a tournament, first match first.
struct PlayerRun: Identifiable {
    struct Stop: Identifiable {
        let match: PlayerMatchDTO
        let opponent: StagePlayer?
        let round: String
        let own: Int
        let theirs: Int
        /// Nil for a draw, or a match without a result.
        let hasWon: Bool?
        let isTitle: Bool

        var id: String { match.matchId }
        var isPlayed: Bool { ["completed", "finished"].contains(match.status.lowercased()) }
    }

    let id: String
    let tournament: String
    let date: String
    let stops: [Stop]
}

struct PlayerForm {
    let runs: [PlayerRun]
    let wins: Int
    let played: Int

    init(matches: [PlayerMatchDTO], playerID: String) {
        var order: [String] = [], groups: [String: [PlayerMatchDTO]] = [:]
        for match in matches {
            if groups[match.tournamentId] == nil { order.append(match.tournamentId) }
            groups[match.tournamentId, default: []].append(match)
        }
        runs = order.map { id in
            let group = (groups[id] ?? []).sorted { ($0.startDateTime ?? "") < ($1.startDateTime ?? "") }
            let day = group.last?.startDateTime.flatMap { try? Date($0, strategy: .iso8601) }
            let name = group.first?.tournamentName ?? ""
            return PlayerRun(
                id: id,
                tournament: TournamentClassifier.isQualifier(name) ? name : SeasonHubViewModel.names(for: name).full,
                date: day.map { AppDateFormatter.display("MMMy").string(from: $0) } ?? "",
                stops: group.map { Self.stop($0, playerID: playerID) }
            )
        }
        let results = runs.flatMap(\.stops).filter(\.isPlayed)
        played = results.count
        wins = results.filter { $0.hasWon == true }.count
    }

    private static func stop(_ match: PlayerMatchDTO, playerID: String) -> PlayerRun.Stop {
        let isHome = match.homePlayerId == playerID
        let own = (isHome ? match.homePlayerScore : match.awayPlayerScore) ?? 0
        let theirs = (isHome ? match.awayPlayerScore : match.homePlayerScore) ?? 0
        let opponent = isHome ? match.awayPlayer.flatMap { StagePlayer(id: match.awayPlayerId, player: $0) } : StagePlayer(id: match.homePlayerId, player: match.homePlayer)
        let isPlayed = ["completed", "finished"].contains(match.status.lowercased())
        let hasWon = isPlayed && own != theirs ? own > theirs : nil
        return PlayerRun.Stop(
            match: match, opponent: opponent, round: RoundName.localized(match.round), own: own, theirs: theirs, hasWon: hasWon,
            isTitle: hasWon == true && match.round.trimmingCharacters(in: .whitespaces).lowercased() == "final"
        )
    }
}

/// A player and their neighbours in the list they were opened from.
@Observable
final class PlayerStageModel {

    struct Page: Identifiable {
        let details: PlayerDetailPresentation
        let player: StagePlayer
        var id: String { details.playerId }
    }

    enum FormState { case loading, loaded(PlayerForm), failed }

    let pages: [Page]
    /// The page on screen.
    var currentID: String?
    private(set) var forms: [String: FormState] = [:]

    init(players: [PlayerDetailPresentation], index: Int) {
        var seen = Set<String>()
        pages = players.compactMap { details in
            guard seen.insert(details.playerId).inserted,
                  let player = StagePlayer(id: details.playerId, first: details.firstName, last: details.surname,
                                           flag: details.flagEmoji, photoURL: details.photoUrl) else { return nil }
            return Page(details: details, player: player)
        }
        currentID = players.indices.contains(index) ? players[index].playerId : pages.first?.id
    }

    func neighbour(of id: String, by step: Int) -> Page? {
        guard let index = pages.firstIndex(where: { $0.id == id }), pages.indices.contains(index + step) else { return nil }
        return pages[index + step]
    }

    func loadForm(of id: String) async {
        if case .loaded = forms[id] { return }
        forms[id] = .loading
        // Pages flicked past don't need their matches.
        try? await Task.sleep(for: .milliseconds(150))
        guard !Task.isCancelled else { return }
        do {
            let matches = try await SupabaseAPI.fetchLatestMatches(playerId: id)
            let hidesUndecided = UserDefaults.standard.bool(forKey: "hide_tbd_matches")
            forms[id] = .loaded(PlayerForm(matches: hidesUndecided ? matches.filter { !$0.hasBothPlayersTBD } : matches, playerID: id))
        } catch {
            if !Task.isCancelled { forms[id] = .failed }
        }
    }
}
