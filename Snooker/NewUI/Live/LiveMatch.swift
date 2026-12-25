//
//  LiveMatch.swift
//  Snooker
//

import Foundation

struct LiveFrame: Identifiable, Equatable {
    let number: Int
    let home: Int
    let away: Int
    /// Highest break of 50 or more, 0 without one.
    let homeBreak: Int
    let awayBreak: Int

    var id: Int { number }
}

/// A match in play, frame by frame.
struct LiveMatch: Identifiable, Equatable {
    let duel: Duel
    let round: String
    let tournament: String?
    let bestOf: Int?
    /// Everything played so far, including the frame on the table.
    let frames: [LiveFrame]
    /// The frame on the table; nil between frames.
    let current: LiveFrame?

    var id: String { duel.id }

    init(match: MatchDTO) {
        duel = Duel(match: match)
        round = match.round
        tournament = match.tournamentName
        bestOf = match.numberOfFrames
        frames = (match.frames ?? []).sorted { $0.frameNumber < $1.frameNumber }.map {
            LiveFrame(number: $0.frameNumber, home: $0.homePlayerPoints ?? 0, away: $0.awayPlayerPoints ?? 0,
                      homeBreak: $0.homePlayerFiftyPlusBreaks ?? 0, awayBreak: $0.awayPlayerFiftyPlusBreaks ?? 0)
        }
        // The last frame is still being played once it exceeds the frames already won.
        current = frames.count > duel.home.score + duel.away.score ? frames.last : nil
    }

    /// Frames needed to win. Unknown, or none at all, when a match can end level.
    var target: Int? { bestOf.flatMap { $0 % 2 == 1 ? $0 / 2 + 1 : nil } }

    /// What is at stake, for under the score.
    var stake: String? {
        guard let target else { return nil }
        switch (duel.home.score == target - 1, duel.away.score == target - 1) {
        case (true, true): return L10n.LiveStage.decider
        case (true, false), (false, true): return L10n.LiveStage.matchPoint
        default: return L10n.LiveStage.firstTo(target)
        }
    }
}
