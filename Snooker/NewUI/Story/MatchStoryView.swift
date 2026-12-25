//
//  MatchStoryView.swift
//  Snooker
//
//  Two faces, one score, one sentence. A finger down the rows moves through
//  the match: the score winds back, the sentence tells what that frame meant
//  and whoever has the upper hand grows.
//

import SwiftUI

struct MatchStoryView: View {
    let model: MatchStoryModel
    let onHome: () -> Void
    let onAway: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let top = proxy.safeAreaInsets.top
            let height = proxy.size.height + top
            // Long matches need the room more than the faces do.
            let ball = min(proxy.size.width * 0.41, height * (model.rows.count > 13 ? 0.16 : 0.2))
            VStack(spacing: 0) {
                stage(width: proxy.size.width, top: top, ball: ball)
                sentence
                    .padding(.top, 40)
                    .padding(.horizontal, 20)
                content
                    .frame(maxWidth: 640, maxHeight: .infinity)
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                footer
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
            }
            .ignoresSafeArea(edges: .top)
        }
        .background(Color(.systemBackground))
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .sensoryFeedback(.selection, trigger: model.cursor) { _, new in new != nil }
        .task(id: model.hasLoaded) { await model.open(animated: !reduceMotion) }
    }

    // MARK: Faces and score

    private func stage(width: CGFloat, top: CGFloat, ball: CGFloat) -> some View {
        let height = top + 40 + ball + 12
        let lean = reduceMotion ? 0 : CGFloat(model.momentum)
        return HStack(spacing: 3) {
            StoryHalf(player: model.home, isHome: true, ball: ball, scale: 0.86 + lean * 0.14, top: top, onTap: onHome)
            StoryHalf(player: model.away, isHome: false, ball: ball, scale: 0.86 - lean * 0.14, top: top, onTap: onAway)
        }
        .frame(width: width, height: height)
        .animation(.spring(response: 0.45, dampingFraction: 0.6), value: model.reached)
        .overlay(alignment: .bottom) { plate.offset(y: 32).allowsHitTesting(false) }
        .zIndex(1)
    }

    private var plate: some View {
        VStack(spacing: 1) {
            if model.isUpcoming, model.rows.isEmpty {
                Text(verbatim: model.date.map { AppDateFormatter.display(AppDateFormatter.Template.time).string(from: $0) } ?? L10n.Common.tbd)
                    .font(.stage(24, weight: .black))
            } else {
                let score = model.shownScore
                HStack(spacing: 10) {
                    Text(verbatim: "\(score.home)").contentTransition(.numericText(value: Double(score.home)))
                    Text(verbatim: "–").opacity(0.45)
                    Text(verbatim: "\(score.away)").contentTransition(.numericText(value: Double(score.away)))
                }
                // The final score sets the size, so it doesn't jump on the way there.
                .font(.stage(max(model.score.home, model.score.away) > 9 ? 29 : 36, weight: .black))
                .monospacedDigit()
                .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.9), value: score)
            }
            switch model.phase {
            case .live: Text(L10n.MatchStatus.live).font(.caption.weight(.bold)).foregroundStyle(.red)
            case .paused(let label): Text(verbatim: label).font(.caption.weight(.bold)).foregroundStyle(.secondary)
            case .upcoming where !model.rows.isEmpty:
                Text(L10n.MatchDetail.headToHead).font(.caption.weight(.bold)).foregroundStyle(.secondary)
            case .upcoming, .finished: EmptyView()
            }
        }
        .lineLimit(1)
        .padding(.horizontal, 16)
        .frame(height: 64)
        .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: spokenScore))
    }

    private var spokenScore: String {
        if model.isUpcoming, model.rows.isEmpty {
            return model.date.map { AppDateFormatter.display(AppDateFormatter.Template.time).string(from: $0) } ?? L10n.Common.tbd
        }
        let score = "\(model.shownScore.home) – \(model.shownScore.away)"
        return switch model.phase {
        case .live: "\(score), \(L10n.MatchStatus.live)"
        case .paused(let label): "\(score), \(label)"
        case .upcoming: "\(L10n.MatchDetail.headToHead), \(score)"
        case .finished: score
        }
    }

    // MARK: Sentence

    private var sentence: some View {
        VStack(spacing: 4) {
            Text(verbatim: model.title)
                .font(.stage(22))
                .tracking(-0.4)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
                .frame(height: 58)
                .id(model.title)
                .transition(.opacity)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: model.detail)
                .font(.subheadline.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        // The rows race by while the page opens; the sentence waits for the end.
        .opacity(model.opening == nil ? 1 : 0)
        .animation(.easeOut(duration: 0.18), value: model.title)
        .animation(.easeOut(duration: 0.3), value: model.opening == nil)
    }

    // MARK: Rows

    @ViewBuilder private var content: some View {
        if !model.rows.isEmpty {
            StoryRows(model: model)
        } else if model.hasFailed {
            VStack(spacing: 12) {
                Text(L10n.Common.genericError).foregroundStyle(.secondary)
                Button(L10n.SeasonHub.retry) { model.retry() }.buttonStyle(.borderedProminent)
            }
        } else if !model.hasLoaded {
            ProgressView().controlSize(.large)
        } else if !model.isUpcoming {
            Text(L10n.MatchDetail.framesEmpty).foregroundStyle(.secondary).multilineTextAlignment(.center)
        } else {
            Color.clear
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: [model.tournament, model.round].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.footnote.weight(.bold))
                if let date = model.date {
                    Text(verbatim: [AppDateFormatter.Template.dayShortMonthYear, AppDateFormatter.Template.time]
                        .map { AppDateFormatter.display($0).string(from: date) }.joined(separator: " · "))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            if model.rows.count > 1 {
                Button { model.toggleTelling() } label: {
                    Image(systemName: model.isTelling ? "pause.fill" : "play.fill")
                        .contentTransition(.symbolEffect(.replace))
                        .font(.body.weight(.bold))
                        .foregroundStyle(Color(.systemBackground))
                        .frame(width: 44, height: 44)
                        .background(.primary, in: Circle())
                }
                .buttonStyle(PressStyle(scale: 0.92))
                .accessibilityLabel(model.isTelling ? L10n.MatchStory.pause : L10n.MatchStory.play)
            }
        }
        .frame(minHeight: 44)
    }
}

// MARK: - One player

private struct StoryHalf: View {
    let player: StagePlayer?
    let isHome: Bool
    let ball: CGFloat
    let scale: CGFloat
    let top: CGFloat
    let onTap: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let style = player?.style ?? .table
        Button(action: onTap) {
            Rectangle()
                .fill(Color(uiColor: colorScheme == .dark ? style.fill(on: .dark) : style.uiColor))
                .overlay(alignment: .bottom) {
                    face(style)
                        .frame(width: ball, height: ball)
                        .scaleEffect(scale, anchor: .bottom)
                        .padding(.bottom, 12)
                }
                .overlay(alignment: isHome ? .topLeading : .topTrailing) {
                    Text(verbatim: player?.familyName ?? L10n.Common.tbd)
                        .font(.stage(22))
                        .tracking(-0.4)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .padding(.horizontal, 20)
                        .padding(.top, top + 2)
                }
                .foregroundStyle(style.ink)
                .clipped()
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.99))
        .disabled(player == nil)
        .accessibilityLabel(Text(verbatim: player?.fullName ?? L10n.Common.tbd))
    }

    @ViewBuilder private func face(_ style: PlayerStyle) -> some View {
        if let player {
            PlayerBall(player: player).overlay { Circle().strokeBorder(style.ink.opacity(0.3), lineWidth: 2) }
        } else {
            Circle().strokeBorder(style.ink.opacity(0.5), lineWidth: 2.5)
        }
    }
}

// MARK: - Rows

/// Every row at once, however many there are: past about twenty only the one
/// being read keeps its numbers.
private struct StoryRows: View {
    let model: MatchStoryModel

    private static let readable: CGFloat = 16.5
    private static let tallest: CGFloat = 40
    private static let open: CGFloat = 28

    var body: some View {
        GeometryReader { proxy in
            let count = model.rows.count
            let even = min(Self.tallest, proxy.size.height / CGFloat(count))
            let isDense = even < Self.readable
            let shown = model.shownIndex
            let thin = isDense && shown != nil ? (proxy.size.height - Self.open) / CGFloat(count - 1) : even
            let widest = max(1, model.rows.map { max($0.home, $0.away) }.max() ?? 1)
            VStack(spacing: 0) {
                ForEach(Array(model.rows.enumerated()), id: \.element.id) { index, row in
                    let isShown = index == shown
                    StoryRowView(
                        row: row, home: model.home?.style ?? .table, away: model.away?.style ?? .table, widest: widest,
                        isShown: isShown, isReached: index <= model.reached, showsNumbers: !isDense || isShown
                    )
                    .frame(height: isDense && isShown ? Self.open : thin)
                }
            }
            .animation(.easeOut(duration: 0.2), value: model.shownIndex)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { value in
                    let index = min(count - 1, max(0, Int(value.location.y / (even * CGFloat(count)) * CGFloat(count))))
                    if index != model.cursor || model.isTelling { model.read(index) }
                }
            )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.isUpcoming ? L10n.MatchDetail.headToHead : L10n.LiveStage.framesLabel(model.home?.fullName ?? L10n.Common.tbd, model.away?.fullName ?? L10n.Common.tbd))
        .accessibilityValue(spokenValue)
        .accessibilityAdjustableAction { direction in
            let index = model.shownIndex ?? model.rows.count
            model.read(direction == .increment ? index + 1 : index - 1)
        }
    }

    private var spokenValue: String {
        guard let index = model.shownIndex else { return model.title }
        let row = model.rows[index]
        return "\(row.detail), \(row.home) – \(row.away). \(row.title)"
    }
}

private struct StoryRowView: View {
    let row: StoryRow
    let home: PlayerStyle
    let away: PlayerStyle
    let widest: Int
    let isShown: Bool
    let isReached: Bool
    let showsNumbers: Bool

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { proxy in
            let size = min(15, proxy.size.height * 0.68)
            HStack(spacing: 0) {
                points(.home, size: size)
                bar(.home, height: proxy.size.height)
                Text(verbatim: row.label)
                    .font(.system(size: size * 0.86, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .opacity(showsNumbers ? 1 : 0)
                    .frame(width: 38)
                bar(.away, height: proxy.size.height)
                points(.away, size: size)
            }
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxHeight: .infinity)
            .background(isShown ? Color(.secondarySystemFill) : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }

    private func points(_ side: StorySide, size: CGFloat) -> some View {
        Text(verbatim: "\(row.points(side))")
            .font(.system(size: size, weight: row.winner == side ? .heavy : .regular))
            .foregroundStyle(row.winner == side.other ? .secondary : .primary)
            .opacity(showsNumbers ? 1 : 0)
            .frame(width: 40)
    }

    private func bar(_ side: StorySide, height: CGFloat) -> some View {
        let style = side == .home ? home : away
        let thickness = max(3, height * (height < 16 ? 0.7 : 0.6))
        let best = row.best(side)
        return GeometryReader { proxy in
            let length = max(4, proxy.size.width * CGFloat(row.points(side)) / CGFloat(widest))
            let ends = min(thickness / 2, 10)
            UnevenRoundedRectangle(
                topLeadingRadius: side == .home ? ends : 0, bottomLeadingRadius: side == .home ? ends : 0,
                bottomTrailingRadius: side == .home ? 0 : ends, topTrailingRadius: side == .home ? 0 : ends, style: .continuous
            )
            .fill(Color(uiColor: style.fill(on: colorScheme == .dark ? .dark : .light)))
            .overlay(alignment: side == .home ? .trailing : .leading) {
                if best > 0, showsNumbers, thickness >= 11 {
                    Text(verbatim: "\(best)")
                        .font(.system(size: min(12, thickness * 0.8), weight: .bold))
                        .foregroundStyle(style.ink)
                        .padding(.horizontal, 5)
                }
            }
            .opacity(!isReached ? 0.13 : row.winner == side.other ? 0.42 : row.winner == nil ? 0.65 : 1)
            .frame(width: length, height: thickness)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: side == .home ? .trailing : .leading)
        }
    }
}
