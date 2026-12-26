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
            let room = proxy.stageRoom(adding: EdgeInsets(top: top, leading: 0, bottom: 0, trailing: 0))
            let stageWidth = room.isWide ? room.firstSide(proxy.size.width * 0.5) : proxy.size.width
            let full = height + proxy.safeAreaInsets.bottom
            // Beside the frames the stage is narrow and high: one player above the other.
            let isStacked = room.isWide && full > stageWidth * 0.95
            let ball = isStacked ? min((full - top) * 0.31, stageWidth * 0.42)
                : room.isWide ? min(stageWidth / 2 - 40, height * 0.42)
                : room.isTable ? min(proxy.size.width * 0.36, room.stageHeight(0) - top - 82)
                : min(proxy.size.width * 0.41, height * (model.rows.count > 13 ? 0.16 : room.pick(0.2, roomy: 0.24)))
            // Beside each other on a wide window; one layout type, so a turn moves the same views.
            let layout = room.isWide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
            layout {
                stage(size: CGSize(width: stageWidth, height: room.isWide ? full : room.stageHeight(top + 40 + ball + 12)),
                      insets: EdgeInsets(top: top, leading: 0, bottom: proxy.safeAreaInsets.bottom, trailing: 0), ball: ball, room: room, isStacked: isStacked)
                VStack(spacing: 0) {
                    sentence(isRoomy: room.isRoomy)
                        .padding(.top, room.isWide ? top + 12 : room.isTable ? StageFold.margin + 4 : 40)
                        .padding(.horizontal, 20)
                    content(isRoomy: room.isRoomy)
                        .frame(maxWidth: room.pick(640, roomy: 760), maxHeight: .infinity)
                        .padding(.horizontal, room.pick(12, roomy: 24))
                        .padding(.top, room.pick(8, roomy: 16))
                    footer
                        .padding(.horizontal, room.pick(20, roomy: 28))
                        .padding(.vertical, 8)
                        .padding(.bottom, room.isWide ? proxy.safeAreaInsets.bottom : 0)
                }
            }
            .frame(width: proxy.size.width, height: room.isWide ? full : height)
            .ignoresSafeArea(edges: room.isWide ? .vertical : .top)
        }
        .background(Color(.systemBackground))
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .sensoryFeedback(.selection, trigger: model.cursor) { _, new in new != nil }
        .task(id: model.hasLoaded) { await model.open(animated: !reduceMotion) }
    }

    // MARK: Faces and score

    private func stage(size: CGSize, insets: EdgeInsets, ball: CGFloat, room: StageRoom, isStacked: Bool) -> some View {
        let lean = reduceMotion ? 0 : CGFloat(model.momentum)
        let layout = isStacked ? AnyLayout(VStackLayout(spacing: 3)) : AnyLayout(HStackLayout(spacing: 3))
        // Stacked, both have the same height below the bar at the top.
        let first = isStacked ? insets.top + (size.height - insets.top - 3) / 2 : nil
        return layout {
            StoryHalf(player: model.home, isHome: true, ball: ball, scale: 0.86 + lean * 0.14, insets: insets, room: room, isStacked: isStacked, onTap: onHome)
                .frame(height: first)
            StoryHalf(player: model.away, isHome: false, ball: ball, scale: 0.86 - lean * 0.14, insets: insets, room: room, isStacked: isStacked, onTap: onAway)
        }
        .frame(width: size.width, height: size.height)
        .animation(.spring(response: 0.45, dampingFraction: 0.6), value: model.reached)
        .overlay(alignment: room.isWide ? .center : .bottom) {
            // Between two players above each other, below two faces with the whole height, on the edge otherwise. Never across a fold.
            plate.scaleEffect(room.pick(1, roomy: 1.35)).offset(y: isStacked ? insets.top / 2 : room.isWide ? ball / 2 + 72 : room.isTable ? -StageFold.margin - 8 : 32).allowsHitTesting(false)
        }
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

    private func sentence(isRoomy: Bool) -> some View {
        VStack(spacing: 4) {
            Text(verbatim: model.title)
                .font(.stage(isRoomy ? 32 : 22))
                .tracking(-0.4)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
                .frame(height: isRoomy ? 84 : 58)
                .id(model.title)
                .transition(.opacity)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: model.detail)
                .font((isRoomy ? Font.title3 : .subheadline).weight(.medium))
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

    @ViewBuilder private func content(isRoomy: Bool) -> some View {
        if !model.rows.isEmpty {
            StoryRows(model: model, tallest: isRoomy ? 54 : 40)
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
    let insets: EdgeInsets
    let room: StageRoom
    /// One above the other: name and face in opposite corners, mirrored for the second player.
    let isStacked: Bool
    let onTap: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let style = player?.style ?? .table
        Button(action: onTap) {
            Color.clear
                .overlay(alignment: isStacked ? (isHome ? .trailing : .leading) : room.isWide ? .center : .bottom) {
                    face(style)
                        .frame(width: ball, height: ball)
                        .scaleEffect(scale, anchor: isStacked ? (isHome ? .trailing : .leading) : .bottom)
                        .padding(.bottom, room.isWide ? 0 : room.isTable ? 24 : 12)
                        .padding(.horizontal, isStacked ? 24 : 0)
                        .padding(.top, isStacked && isHome ? insets.top : 0)
                }
                .overlay(alignment: isStacked && !isHome ? .bottomTrailing : isHome ? .topLeading : .topTrailing) {
                    name
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(.horizontal, isStacked ? 24 : 20)
                        // Never under the face beside it.
                        .padding(isHome ? .trailing : .leading, isStacked ? ball + 12 : 0)
                        .padding(.top, insets.top + room.pick(2, roomy: isStacked ? 16 : 10))
                        .padding(.bottom, isStacked ? max(24, insets.bottom + 8) : 0)
                }
                .foregroundStyle(style.ink)
                .clipped()
                // The colour runs on under a bar at the side, the player doesn't.
                .background(Color(uiColor: colorScheme == .dark ? style.fill(on: .dark) : style.uiColor).ignoresSafeArea(edges: .horizontal))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.99))
        .disabled(player == nil)
        .accessibilityLabel(Text(verbatim: player?.fullName ?? L10n.Common.tbd))
    }

    private var name: some View {
        VStack(alignment: isHome ? .leading : .trailing, spacing: 0) {
            if isStacked, let given = player?.givenName, !given.isEmpty {
                Text(verbatim: given).font(.title2.weight(.semibold))
            }
            Text(verbatim: player?.familyName ?? L10n.Common.tbd)
                .font(.stage(isStacked ? 40 : room.pick(22, roomy: 32)))
                .tracking(-0.4)
        }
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
    let tallest: CGFloat

    private static let readable: CGFloat = 16.5
    private static let open: CGFloat = 28

    var body: some View {
        GeometryReader { proxy in
            let count = model.rows.count
            let even = min(tallest, proxy.size.height / CGFloat(count))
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
            // Rows taller than any on an iPhone take larger numbers.
            let size = min(proxy.size.height > 40 ? 20 : 15, proxy.size.height * 0.68)
            HStack(spacing: 0) {
                points(.home, size: size)
                bar(.home, height: proxy.size.height)
                Text(verbatim: row.label)
                    .font(.system(size: size * 0.86, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .opacity(showsNumbers ? 1 : 0)
                    .frame(width: size > 15 ? 52 : 38)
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
            .frame(width: size > 15 ? 52 : 40)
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
                        .font(.system(size: min(thickness > 24 ? 16 : 12, thickness * 0.8), weight: .bold))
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
