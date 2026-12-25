//
//  MatchWidget.swift
//  SnookerWidget
//
//  The match that matters now, on the Home Screen and the Lock Screen.
//

import SwiftUI
import WidgetKit

struct MatchWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "MatchWidget", provider: MatchProvider()) { entry in
            MatchWidgetView(entry: entry)
        }
        .configurationDisplayName("widget.match.name")
        .description("widget.match.description")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

struct MatchWidgetView: View {
    let entry: MatchEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        if let match = entry.match {
            content(match)
                .widgetURL(MatchLink.url(for: match.duel.id))
        } else {
            empty
        }
    }

    @ViewBuilder private func content(_ match: FeaturedMatch) -> some View {
        let duel = match.duel
        switch family {
        case .accessoryInline:
            Text(verbatim: "\(duel.home.name)–\(duel.away.name) \(duel.showsScore ? "\(duel.home.score)–\(duel.away.score)" : duel.when(at: entry.date))")
        case .accessoryRectangular:
            rectangular(match)
        case .systemSmall:
            small(match)
        default:
            wide(match)
        }
    }

    // MARK: Home Screen

    /// Without its background (StandBy, tinted icons) dark ink would vanish.
    private func ink(_ side: DuelSide) -> Color {
        showsBackground && renderingMode == .fullColor ? side.player.half.ink : .white
    }

    private func small(_ match: FeaturedMatch) -> some View {
        let duel = match.duel
        return VStack(spacing: 0) {
            smallRow(duel.home, of: duel)
            smallRow(duel.away, of: duel)
        }
        .overlay {
            Text(verbatim: match.status(at: entry.date))
                .font(.system(size: 12, weight: .bold))
                .monospacedDigit()
                .lineLimit(1)
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Color.stageStrip, in: Capsule())
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
        }
        .containerBackground(for: .widget) {
            VStack(spacing: 0) {
                duel.home.player.half.color
                duel.away.player.half.color
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: match.spoken(at: entry.date)))
    }

    private func smallRow(_ side: DuelSide, of duel: Duel) -> some View {
        let isHome = side == duel.home
        return HStack(spacing: 8) {
            FaceBall(player: side.player, side: 44)
            // Beside a score there is no room for the wide letters.
            Text(verbatim: side.name)
                .font(duel.showsScore ? .system(size: 16, weight: .heavy) : .stage(16))
                .minimumScaleFactor(0.55)
                .frame(maxWidth: .infinity, alignment: .leading)
            if duel.showsScore {
                Text(verbatim: "\(side.score)").font(.stage(28, weight: .black)).monospacedDigit().fixedSize()
            }
        }
        .lineLimit(1)
        .opacity(duel.hasLost(side) ? 0.7 : 1)
        .foregroundStyle(ink(side))
        .padding(.horizontal, 14)
        // Away from the label on the seam.
        .padding(isHome ? .bottom : .top, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private static let stripHeight: CGFloat = 38
    private static let rowHeight: CGFloat = 44

    private func wide(_ match: FeaturedMatch) -> some View {
        let duel = match.duel
        let others = family == .systemLarge ? Array(match.others.prefix(4)) : []
        let below = Self.stripHeight + (others.isEmpty ? 0 : CGFloat(others.count) * Self.rowHeight + 6)
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                half(duel.home, of: duel, isHome: true, isTall: family == .systemLarge && others.count < 3)
                half(duel.away, of: duel, isHome: false, isTall: family == .systemLarge && others.count < 3)
            }
            VStack(spacing: 0) {
                HStack {
                    Text(verbatim: [match.tournament, RoundName.localized(match.round)].filter { !$0.isEmpty }.joined(separator: " · "))
                        .foregroundStyle(.white.opacity(0.75))
                    Spacer(minLength: 12)
                    Text(verbatim: match.status(at: entry.date)).monospacedDigit().layoutPriority(1)
                }
                .font(.system(size: 13, weight: .bold))
                .lineLimit(1)
                .padding(.horizontal, 16)
                .frame(height: Self.stripHeight)
                ForEach(others) { other in
                    if let url = MatchLink.url(for: other.id) { Link(destination: url) { row(other) } }
                }
            }
            .frame(height: below, alignment: .top)
            .foregroundStyle(.white)
        }
        .containerBackground(for: .widget) {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    duel.home.player.half.color
                    duel.away.player.half.color
                }
                Color.stageStrip.frame(height: below)
            }
        }
        .accessibilityElement(children: others.isEmpty ? .ignore : .contain)
        .accessibilityLabel(Text(verbatim: match.spoken(at: entry.date)))
    }

    private func half(_ side: DuelSide, of duel: Duel, isHome: Bool, isTall: Bool) -> some View {
        DuelHalf(player: side.player, score: duel.showsScore ? side.score : nil, isHome: isHome,
                 hasLost: duel.hasLost(side), ballSide: isTall ? 104 : family == .systemLarge ? 84 : 72, isTall: isTall, ink: ink(side))
    }

    private func row(_ duel: Duel) -> some View {
        HStack(spacing: 8) {
            FaceBall(player: duel.home.player, side: 30, ring: duel.home.player.onBlack)
            Text(verbatim: duel.home.name).frame(maxWidth: .infinity, alignment: .leading).opacity(duel.hasLost(duel.home) ? 0.6 : 1)
            Text(verbatim: duel.showsScore ? "\(duel.home.score)–\(duel.away.score)" : duel.when(at: duel.date ?? entry.date))
                .foregroundStyle(.white.opacity(duel.showsScore ? 1 : 0.75))
                .monospacedDigit()
                .fixedSize()
            Text(verbatim: duel.away.name).frame(maxWidth: .infinity, alignment: .trailing).opacity(duel.hasLost(duel.away) ? 0.6 : 1)
            FaceBall(player: duel.away.player, side: 30, ring: duel.away.player.onBlack)
        }
        .font(.system(size: 14, weight: .bold))
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 16)
        .frame(height: Self.rowHeight)
        .accessibilityElement(children: .combine)
    }

    // MARK: Lock Screen

    private func rectangular(_ match: FeaturedMatch) -> some View {
        let duel = match.duel
        return VStack(alignment: .leading, spacing: 1) {
            ForEach([duel.home, duel.away], id: \.name) { side in
                HStack {
                    Text(verbatim: side.name)
                    Spacer(minLength: 4)
                    if duel.showsScore { Text(verbatim: "\(side.score)").monospacedDigit() }
                }
                .font(.system(size: 16, weight: .heavy))
                .opacity(duel.hasLost(side) ? 0.6 : 1)
            }
            Text(verbatim: "\(match.status(at: entry.date)) · \(RoundName.localized(match.round))").font(.system(size: 12, weight: .semibold)).opacity(0.8)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .containerBackground(.clear, for: .widget)
    }

    private var empty: some View {
        Text(verbatim: L10n.Widget.openApp)
            .font(.system(size: 14, weight: .bold))
            .multilineTextAlignment(.center)
            .foregroundStyle(.white)
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .containerBackground(for: .widget) { PlayerStyle.table.color }
    }
}

// MARK: - Words

private extension DuelSide {
    var name: String {
        if let player { return player.familyName }
        return candidates.count == 2 ? candidates.map(\.familyName).joined(separator: " / ") : L10n.Common.tbd
    }
}

private extension Duel {
    /// "20:00" today, "Fri 20:00" this week, "10 Jan 20:00" after that.
    func when(at now: Date) -> String {
        guard let date else { return L10n.Common.tbd }
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
        let time = AppDateFormatter.display(AppDateFormatter.Template.time).string(from: date)
        guard days != 0 else { return time }
        let day = AppDateFormatter.display((1...6).contains(days) ? "EEE" : AppDateFormatter.Template.dayShortMonth).string(from: date)
        return "\(day) \(time)"
    }
}

private extension FeaturedMatch {
    /// A widget is minutes old at best, so a running score says when it was read.
    func status(at now: Date) -> String {
        switch duel.phase {
        case .upcoming: duel.when(at: now)
        case .live: L10n.Widget.asOf(AppDateFormatter.display(AppDateFormatter.Template.time).string(from: asOf))
        case .paused(let reason): reason
        case .finished: L10n.MatchStatus.completed
        }
    }

    func spoken(at now: Date) -> String {
        let players = duel.showsScore
            ? "\(duel.home.name) \(duel.home.score), \(duel.away.name) \(duel.away.score)"
            : "\(duel.home.name) \(L10n.Common.versus) \(duel.away.name)"
        return "\(players). \(status(at: now)). \(tournament), \(RoundName.localized(round))"
    }
}
