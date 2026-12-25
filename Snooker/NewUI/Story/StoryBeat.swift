//
//  StoryBeat.swift
//  Snooker
//
//  What each frame meant to the match, worked out from the points alone.
//  Knows nothing about names, languages or the screen.
//

import Foundation

enum StorySide: Equatable {
    case home, away
    var other: StorySide { self == .home ? .away : .home }
}

struct StoryScore: Equatable {
    var home = 0
    var away = 0

    subscript(side: StorySide) -> Int {
        get { side == .home ? home : away }
        set { if side == .home { home = newValue } else { away = newValue } }
    }
}

/// The side is the one the sentence is about; scores are seen from there.
enum StoryBeat: Equatable {
    case won(StorySide, Int, Int)
    case wonWithoutLoss(StorySide)
    /// The widest gap they came back from, larger number first.
    case wonFromBehind(StorySide, Int, Int)
    case wonDecider(StorySide)
    case endedLevel
    case maximum(StorySide)
    case opened(StorySide)
    case openedWithCentury(StorySide, Int)
    case allSquare
    case stayedIn(StorySide)
    case oneAway(StorySide)
    case levelled(StorySide, Int)
    case century(StorySide, Int)
    case endedRun(StorySide, Int)
    case run(StorySide, Int)
    case shutOut(StorySide)
    case close(StorySide, Int)
    case firstLead(StorySide)
    case aheadAgain(StorySide)
    case pulledBack(StorySide, Int, Int)
    case ahead(StorySide, Int, Int)
    case inPlay
    /// The records don't say who won the frame.
    case unknown
}

struct StoryFrame: Equatable {
    let number: Int
    let home: Int
    let away: Int
    let homeBreak: Int
    let awayBreak: Int

    func points(_ side: StorySide) -> Int { side == .home ? home : away }
    func best(_ side: StorySide) -> Int { side == .home ? homeBreak : awayBreak }
}

struct StoryStep: Equatable {
    let frame: StoryFrame
    let winner: StorySide?
    /// The match score once the frame was over.
    let score: StoryScore
    let beat: StoryBeat
}

enum StoryTeller {

    static func steps(frames: [StoryFrame], final: StoryScore, bestOf: Int?, isFinished: Bool) -> [StoryStep] {
        // Walkovers are recorded as frames without a single point.
        guard frames.contains(where: { $0.home + $0.away > 0 }) else { return [] }
        let winners = winners(of: frames, final: final, isFinished: isFinished)
        let target = isFinished ? max(final.home, final.away) : bestOf.flatMap { $0 % 2 == 1 ? $0 / 2 + 1 : nil }

        guard let winners else {
            // The frames don't add up to the result: show them, but claim only the result.
            return frames.enumerated().map { index, frame in
                let isLast = index == frames.count - 1
                return StoryStep(
                    frame: frame, winner: frame.home == frame.away ? nil : frame.home > frame.away ? .home : .away, score: final,
                    beat: isLast && isFinished ? result(final) : .unknown
                )
            }
        }

        var score = StoryScore()
        var past: [StoryScore] = [score]
        var order: [StorySide] = []
        return frames.enumerated().map { index, frame in
            guard let winner = winners[index] else {
                return StoryStep(frame: frame, winner: nil, score: score, beat: .inPlay)
            }
            score[winner] += 1
            order.append(winner)
            let isLast = index == frames.count - 1
            let beat = isLast && isFinished
                ? ending(score, past: past, target: target)
                : beat(frame, winner: winner, score: score, past: past, order: order, target: target)
            past.append(score)
            return StoryStep(frame: frame, winner: winner, score: score, beat: beat)
        }
    }

    // MARK: Who won

    /// Nil when the frames can't be made to agree with the result. A nil entry is the frame in play.
    private static func winners(of frames: [StoryFrame], final: StoryScore, isFinished: Bool) -> [StorySide?]? {
        let played = isFinished ? frames.count : min(frames.count, final.home + final.away)
        guard played == final.home + final.away, frames.count - played <= 1 else { return nil }
        var found: [StorySide?] = frames.prefix(played).map { $0.home == $0.away ? nil : $0.home > $0.away ? .home : .away }
        let missing = StoryScore(home: final.home - found.filter { $0 == .home }.count, away: final.away - found.filter { $0 == .away }.count)
        guard missing.home >= 0, missing.away >= 0 else { return nil }
        // Level on points, decided on the black: the result tells who won, unless both sides miss frames.
        if missing.home > 0 || missing.away > 0 {
            guard missing.home == 0 || missing.away == 0 else { return nil }
            let side: StorySide = missing.home > 0 ? .home : .away
            found = found.map { $0 ?? side }
        }
        return found + Array(repeating: nil, count: frames.count - played)
    }

    // MARK: What it meant

    private static func result(_ score: StoryScore) -> StoryBeat {
        if score.home == score.away { return .endedLevel }
        let winner: StorySide = score.home > score.away ? .home : .away
        return .won(winner, score[winner], score[winner.other])
    }

    private static func ending(_ score: StoryScore, past: [StoryScore], target: Int?) -> StoryBeat {
        guard score.home != score.away else { return .endedLevel }
        let winner: StorySide = score.home > score.away ? .home : .away, loser = winner.other
        if score[loser] == 0, score[winner] >= 3 { return .wonWithoutLoss(winner) }
        if let low = past.max(by: { $0[loser] - $0[winner] < $1[loser] - $1[winner] }), low[loser] - low[winner] >= 2,
           low[loser] >= (target ?? 0) / 2 {
            return .wonFromBehind(winner, low[loser], low[winner])
        }
        if let target, target > 1, score[loser] == target - 1 { return .wonDecider(winner) }
        return result(score)
    }

    private static func beat(
        _ frame: StoryFrame, winner: StorySide, score: StoryScore, past: [StoryScore], order: [StorySide], target: Int?
    ) -> StoryBeat {
        let loser = winner.other, own = score[winner], theirs = score[loser], best = frame.best(winner)

        if best >= 147 { return .maximum(winner) }
        if order.count == 1 { return best >= 100 ? .openedWithCentury(winner, best) : .opened(winner) }
        if let target, target > 1 {
            if own == target { return result(score) }
            if own == target - 1, theirs == target - 1 { return .allSquare }
            if theirs == target - 1 { return .stayedIn(winner) }
            if own == target - 1 { return .oneAway(winner) }
        }
        if best >= 100 { return .century(winner, best) }

        let run = order.reversed().prefix { $0 == winner }.count
        let broken = order.dropLast().reversed().prefix { $0 == loser }.count
        if broken >= 3 { return .endedRun(winner, broken) }
        if own == theirs { return .levelled(winner, own) }
        if run >= 3 { return .run(winner, run) }
        if own == theirs + 1 {
            let hasLed = past.contains { $0[winner] > $0[loser] }, hasTrailed = past.contains { $0[winner] < $0[loser] }
            if hasLed { return .aheadAgain(winner) }
            if hasTrailed { return .firstLead(winner) }
        }
        if frame.points(loser) == 0, frame.points(winner) > 0 { return .shutOut(loser) }
        let margin = frame.points(winner) - frame.points(loser)
        if (1...7).contains(margin) { return .close(winner, margin) }
        return own > theirs ? .ahead(winner, own, theirs) : .pulledBack(winner, own, theirs)
    }
}
