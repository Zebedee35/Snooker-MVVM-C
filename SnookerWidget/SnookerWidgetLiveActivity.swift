//
//  SnookerWidgetLiveActivity.swift
//  SnookerWidget
//
//  Created by Tayfun Susamcioglu on 5.06.2026.
//
//  SwiftUI UI for the Lock Screen / Banner presentation and the Dynamic Island.
//  Uses the shared MatchLiveActivityAttributes (also in the App target).
//

import ActivityKit
import WidgetKit
import SwiftUI

struct SnookerWidgetLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: MatchLiveActivityAttributes.self) { context in
            // MARK: Lock Screen / Banner (expanded, full-width)
            let _ = adoptAppLanguage()
            if SharedStore.usesClassic {
                LockScreenLiveActivityView(context: context)
                    .activityBackgroundTint(Color.black.opacity(0.85))
                    .activitySystemActionForegroundColor(.white)
            } else {
                MatchActivityLockScreen(duel: ActivityDuel(context.attributes, context.state),
                                        tournament: EventName.names(for: context.attributes.tournamentName).full)
                    .activityBackgroundTint(.stageStrip)
                    .activitySystemActionForegroundColor(.white)
                    .widgetURL(MatchLink.url(for: context.attributes.matchId))
            }

        } dynamicIsland: { context in
            let _ = adoptAppLanguage()
            return SharedStore.usesClassic ? classicIsland(context) : island(context)
        }
    }

    // MARK: New design

    private func island(_ context: ActivityViewContext<MatchLiveActivityAttributes>) -> DynamicIsland {
        let duel = ActivityDuel(context.attributes, context.state)
        return DynamicIsland {
            DynamicIslandExpandedRegion(.leading) {
                IslandSide(player: duel.home, score: duel.homeScore, isHome: true, ballSide: 56, scoreSize: 38)
                    .padding(.leading, 4)
            }
            DynamicIslandExpandedRegion(.trailing) {
                IslandSide(player: duel.away, score: duel.awayScore, isHome: false, ballSide: 56, scoreSize: 38)
                    .padding(.trailing, 4)
            }
            DynamicIslandExpandedRegion(.bottom) {
                VStack(spacing: 9) {
                    HStack {
                        Text(verbatim: duel.headline).font(.system(size: 15, weight: .heavy))
                        Spacer(minLength: 12)
                        Text(verbatim: duel.round).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.75))
                    }
                    .lineLimit(1)
                    if let target = duel.target {
                        RaceRow(home: duel.homeScore, away: duel.awayScore, target: target,
                                homeColor: duel.home.onBlack, awayColor: duel.away.onBlack)
                    }
                }
                .padding(.horizontal, 6)
                .padding(.top, 4)
            }
        } compactLeading: {
            IslandSide(player: duel.home, score: duel.homeScore, isHome: true, ballSide: 24, scoreSize: 15)
        } compactTrailing: {
            IslandSide(player: duel.away, score: duel.awayScore, isHome: false, ballSide: 24, scoreSize: 15)
        } minimal: {
            Text(verbatim: "\(duel.homeScore)–\(duel.awayScore)")
                .font(.system(size: 12, weight: .heavy))
                .monospacedDigit()
                .minimumScaleFactor(0.6)
        }
        .widgetURL(MatchLink.url(for: context.attributes.matchId))
        .keylineTint(duel.homeScore == duel.awayScore ? .white : (duel.homeScore > duel.awayScore ? duel.home : duel.away).onBlack)
    }

    // MARK: Classic design

    private func classicIsland(_ context: ActivityViewContext<MatchLiveActivityAttributes>) -> DynamicIsland {
        DynamicIsland {
            // MARK: Expanded (long-press) presentation
            DynamicIslandExpandedRegion(.leading) {
                PlayerColumn(
                    flag: context.attributes.homeFlag,
                    name: context.attributes.homeName,
                    score: context.state.homeScore,
                    isAtTable: context.state.atTable == "home"
                )
            }
            DynamicIslandExpandedRegion(.trailing) {
                PlayerColumn(
                    flag: context.attributes.awayFlag,
                    name: context.attributes.awayName,
                    score: context.state.awayScore,
                    isAtTable: context.state.atTable == "away"
                )
            }
            DynamicIslandExpandedRegion(.center) {
                Text(verbatim: "\(context.state.homeScore) - \(context.state.awayScore)")
                    .font(.headline.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
            }
            DynamicIslandExpandedRegion(.bottom) {
                HStack {
                    StatusPill(status: context.state.status)
                    Spacer()
                    if !context.attributes.tournamentName.isEmpty {
                        Text(context.attributes.tournamentName)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer()
                    }
                    Text(RoundName.localized(context.state.round))
                        .font(.caption2.weight(.semibold))
                }
            }
        } compactLeading: {
            // Tiny — left of the island
            Text(context.attributes.homeFlag)
        } compactTrailing: {
            // Tiny — right of the island: the live score
            Text(verbatim: "\(context.state.homeScore)-\(context.state.awayScore)")
                .font(.caption2.weight(.bold))
                .monospacedDigit()
        } minimal: {
            // When multiple activities are active
            Text(verbatim: "\(context.state.homeScore)-\(context.state.awayScore)")
                .font(.caption2.weight(.bold))
                .monospacedDigit()
        }
        .widgetURL(URL(string: "snooker://match/\(context.attributes.matchId)"))
        .keylineTint(.green)
    }
}

// MARK: - Lock Screen View

private struct LockScreenLiveActivityView: View {
    let context: ActivityViewContext<MatchLiveActivityAttributes>

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                StatusPill(status: context.state.status)
                Spacer()
                if !context.attributes.tournamentName.isEmpty {
                    Text(context.attributes.tournamentName)
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(1)
                    Spacer()
                }
                Text(RoundName.localized(context.state.round))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.9))
            }

            HStack(alignment: .center) {
                PlayerColumn(
                    flag: context.attributes.homeFlag,
                    name: context.attributes.homeName,
                    score: context.state.homeScore,
                    isAtTable: context.state.atTable == "home"
                )
                Text(verbatim: "\(context.state.homeScore) - \(context.state.awayScore)")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                PlayerColumn(
                    flag: context.attributes.awayFlag,
                    name: context.attributes.awayName,
                    score: context.state.awayScore,
                    isAtTable: context.state.atTable == "away"
                )
            }

            if let brk = context.state.currentBreak, brk > 0,
               context.state.status.lowercased() == "live" {
                Text(L10n.Live.currentBreak(brk))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.green)
            }
        }
        .padding()
    }
}

// MARK: - Reusable pieces

private struct PlayerColumn: View {
    let flag: String
    let name: String
    let score: Int
    let isAtTable: Bool

    var body: some View {
        VStack(spacing: 3) {
            Text(flag).font(.title3)
            Text(name)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if isAtTable {
                Circle().fill(.green).frame(width: 6, height: 6)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct StatusPill: View {
    let status: String

    private var color: Color {
        switch status.lowercased() {
        case "live":      return .red
        case "break":     return .orange
        default:          return .gray   // Completed / Finished
        }
    }

    var body: some View {
        Text(MatchStatusName.badgeOrRaw(status))
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(color))
    }
}

// MARK: - Preview

extension MatchLiveActivityAttributes {
    fileprivate static var preview: MatchLiveActivityAttributes {
        MatchLiveActivityAttributes(
            matchId: "preview",
            tournamentName: "World Championship 2025",
            homeName: "R. O'Sullivan",
            homeFlag: "🏴󠁧󠁢󠁥󠁮󠁧󠁿",
            awayName: "J. Trump",
            awayFlag: "🏴󠁧󠁢󠁥󠁮󠁧󠁿",
            framesToWin: 18
        )
    }
}

extension MatchLiveActivityAttributes.ContentState {
    fileprivate static var live: MatchLiveActivityAttributes.ContentState {
        .init(homeScore: 12, awayScore: 9, status: "Live", round: "Final", currentBreak: 47, atTable: "home")
    }
    fileprivate static var onBreak: MatchLiveActivityAttributes.ContentState {
        .init(homeScore: 12, awayScore: 10, status: "Break", round: "Final", currentBreak: nil, atTable: nil)
    }
}

#Preview("Lock Screen", as: .content, using: MatchLiveActivityAttributes.preview) {
    SnookerWidgetLiveActivity()
} contentStates: {
    MatchLiveActivityAttributes.ContentState.live
    MatchLiveActivityAttributes.ContentState.onBreak
}
