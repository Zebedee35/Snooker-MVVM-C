//
//  MatchActivityViews.swift
//  SnookerWidget
//
//  The Live Activity in the new design. Everything shown comes from the two
//  scores and the status, because that is all a push carries.
//

import ActivityKit
import SwiftUI
import WidgetKit

/// One activity's data in the terms the design uses.
struct ActivityDuel {
    let home: StagePlayer?
    let away: StagePlayer?
    let homeScore: Int
    let awayScore: Int
    let round: String
    let target: Int?
    let phase: String

    init(_ attributes: MatchLiveActivityAttributes, _ state: MatchLiveActivityAttributes.ContentState) {
        func player(_ person: MatchLiveActivityAttributes.Person?, _ name: String, _ flag: String) -> StagePlayer? {
            guard let person else { return StagePlayer(name: name) }
            return StagePlayer(id: person.id, first: person.first, last: person.last, flag: flag, photoURL: nil)
        }
        let pair = StagePlayer.opponents(player(attributes.home, attributes.homeName, attributes.homeFlag),
                                         player(attributes.away, attributes.awayName, attributes.awayFlag))
        home = pair.home
        away = pair.away
        homeScore = state.homeScore
        awayScore = state.awayScore
        round = RoundName.localized(state.round)
        // `framesToWin` is a guess from the round's name, so it is not used here.
        let needed = attributes.bestOf.flatMap { $0 % 2 == 1 ? $0 / 2 + 1 : nil }
        target = needed.flatMap { max(state.homeScore, state.awayScore) <= $0 ? $0 : nil }
        phase = state.status.lowercased()
    }

    var isFinished: Bool { phase == "completed" || phase == "finished" }

    var homeLost: Bool { isFinished && homeScore < awayScore }
    var awayLost: Bool { isFinished && awayScore < homeScore }

    /// The one thing worth saying about the match right now.
    var headline: String {
        if isFinished, homeScore != awayScore {
            let winner = homeScore > awayScore ? home : away
            return L10n.MatchStory.won(winner?.familyName ?? "", "\(max(homeScore, awayScore))–\(min(homeScore, awayScore))")
        }
        guard phase == "live" else { return MatchStatusName.badgeOrRaw(phase) }
        if let target {
            switch (homeScore == target - 1, awayScore == target - 1) {
            case (true, true): return L10n.LiveStage.decider
            case (true, false), (false, true): return L10n.LiveStage.matchPoint
            default: break
            }
        }
        return L10n.LiveStage.frame(homeScore + awayScore + 1)
    }

    var spoken: String {
        "\(home?.familyName ?? L10n.Common.tbd) \(homeScore), \(away?.familyName ?? L10n.Common.tbd) \(awayScore). \(headline)"
    }
}

struct MatchActivityLockScreen: View {
    let duel: ActivityDuel
    let tournament: String

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                DuelHalf(player: duel.home, score: duel.homeScore, isHome: true, hasLost: duel.homeLost, ink: duel.home.half.ink)
                    .background(duel.home.half.color)
                DuelHalf(player: duel.away, score: duel.awayScore, isHome: false, hasLost: duel.awayLost, ink: duel.away.half.ink)
                    .background(duel.away.half.color)
            }
            .frame(height: 94)
            VStack(spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(verbatim: duel.headline).font(.system(size: 16, weight: .heavy))
                    Spacer(minLength: 12)
                    Text(verbatim: [tournament, duel.round].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.75))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                if let target = duel.target {
                    RaceRow(home: duel.homeScore, away: duel.awayScore, target: target,
                            homeColor: duel.home.onBlack, awayColor: duel.away.onBlack)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
        }
        .foregroundStyle(.white)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: duel.spoken))
    }
}

/// Face and score, mirrored for the player on the right.
struct IslandSide: View {
    let player: StagePlayer?
    let score: Int
    let isHome: Bool
    let ballSide: CGFloat
    let scoreSize: CGFloat

    var body: some View {
        HStack(spacing: ballSide < 30 ? 5 : 10) {
            if isHome { ball }
            Text(verbatim: "\(score)")
                .font(.stage(scoreSize))
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(score)))
            if !isHome { ball }
        }
        .foregroundStyle(.white)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(player?.familyName ?? L10n.Common.tbd) \(score)"))
    }

    private var ball: some View { FaceBall(player: player, side: ballSide, ring: player.onBlack) }
}

extension StagePlayer? {
    /// The player's colour, lifted just enough to be seen on black.
    var onBlack: Color { Color(uiColor: half.fill(on: .dark)) }
}
