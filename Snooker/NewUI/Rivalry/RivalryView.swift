//
//  RivalryView.swift
//  Snooker
//
//  Two players and all they have between them. Their matches won push the
//  border between their colours; below, every meeting, each opening its story.
//

import SwiftUI

struct RivalryView: View {
    let model: RivalryModel
    let onPlayer: (StorySide) -> Void
    let onMeeting: (Rivalry.Meeting) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            let full = CGSize(width: proxy.size.width, height: proxy.size.height + insets.top + insets.bottom)
            let room = proxy.stageRoom(adding: EdgeInsets(top: insets.top, leading: 0, bottom: insets.bottom, trailing: 0))
            Group {
                if room.isWide {
                    HStack(spacing: 0) {
                        halves(CGSize(width: room.firstSide(full.width * 0.5), height: full.height), top: insets.top, room: room)
                        ScrollView {
                            details(room)
                                .padding(.top, insets.top + 16)
                                .padding(.bottom, insets.bottom + 32)
                        }
                    }
                } else if room.isTable {
                    VStack(spacing: 0) {
                        halves(CGSize(width: full.width, height: room.stageHeight(0)), top: insets.top, room: room)
                        ScrollView {
                            details(room)
                                .padding(.top, StageFold.margin + 4)
                                .padding(.bottom, insets.bottom + 32)
                        }
                    }
                } else {
                    ScrollView {
                        halves(CGSize(width: full.width, height: insets.top + room.pick(300, roomy: 440)), top: insets.top, room: room)
                        details(room)
                            .padding(.top, 24)
                            .padding(.bottom, insets.bottom + 32)
                    }
                }
            }
            .ignoresSafeArea(edges: .vertical)
            .plainTopEdge()
        }
        .background(Color(.systemBackground))
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .task { await model.load() }
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.7, dampingFraction: 0.72), value: model.rivalry != nil)
    }

    // MARK: Stage

    private func halves(_ size: CGSize, top: CGFloat, room: StageRoom) -> some View {
        let gap: CGFloat = 3
        let first = (size.width - gap) / 2 + CGFloat(model.lean) * size.width * 0.13
        // Both the same size, whatever the border leaves the one behind.
        let ball = min(min(first, size.width - gap - first) - 2 * room.pick(18, roomy: 28), (size.height - top) * (room.isTable ? 0.36 : 0.42))
        return HStack(spacing: gap) {
            RivalryHalf(player: model.home, wins: model.rivalry?.wins.home, isHome: true, ball: ball, top: top, room: room) { onPlayer(.home) }
                .frame(width: first)
            RivalryHalf(player: model.away, wins: model.rivalry?.wins.away, isHome: false, ball: ball, top: top, room: room) { onPlayer(.away) }
                .frame(width: size.width - gap - first)
        }
        .frame(width: size.width, height: size.height)
    }

    // MARK: Details

    private func details(_ room: StageRoom) -> some View {
        VStack(spacing: 0) {
            if let rivalry = model.rivalry {
                Text(verbatim: model.sentence)
                    .font(.stage(room.pick(22, roomy: 32)))
                    .tracking(-0.4)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if rivalry.meetings.count > 2 {
                    Rope(meetings: rivalry.meetings, home: model.home.style, away: model.away.style)
                        .padding(.top, 20)
                }
                VStack(spacing: 18) {
                    ForEach(rivalry.tallies) { TallyRow(tally: $0, home: model.home.style, away: model.away.style, isRoomy: room.isRoomy) }
                }
                .padding(.top, 26)
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(rivalry.meetings.reversed()) { meeting in
                        Button { onMeeting(meeting) } label: { row(meeting, room: room) }
                            .buttonStyle(PressStyle(scale: 0.98))
                        if meeting.id != rivalry.meetings.first?.id { Divider().padding(.leading, room.pick(60, roomy: 74)) }
                    }
                }
                .padding(.top, 24)
            } else if model.hasFailed {
                VStack(spacing: 12) {
                    Text(L10n.Common.genericError).foregroundStyle(.secondary)
                    Button(L10n.SeasonHub.retry) { Task { await model.load() } }.buttonStyle(.borderedProminent)
                }
                .padding(.top, 40)
            } else {
                ProgressView().controlSize(.large).padding(.top, 60)
            }
        }
        .frame(maxWidth: room.pick(640, roomy: 720))
        .padding(.horizontal, room.pick(20, roomy: 28))
        .frame(maxWidth: .infinity)
    }

    private func row(_ meeting: Rivalry.Meeting, room: StageRoom) -> some View {
        let side = room.pick(CGFloat(46), roomy: 58)
        return HStack(spacing: 14) {
            Group {
                if let winner = meeting.winner {
                    PlayerBall(player: winner == .home ? model.home : model.away)
                } else {
                    Circle().strokeBorder(.secondary, lineWidth: 2)
                }
            }
            .frame(width: side, height: side)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: meeting.tournament).font(room.pick(Font.body, roomy: .title3).weight(.semibold))
                Text(verbatim: "\(meeting.round) · \(meeting.date)").font(room.pick(Font.subheadline, roomy: .body)).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            Spacer(minLength: 8)
            HStack(spacing: 5) {
                Text(verbatim: "\(meeting.home)").foregroundStyle(meeting.winner == .away ? .secondary : .primary)
                Text(verbatim: "–").foregroundStyle(.tertiary)
                Text(verbatim: "\(meeting.away)").foregroundStyle(meeting.winner == .home ? .secondary : .primary)
            }
            .font(.stage(room.pick(18, roomy: 24)))
            .monospacedDigit()
            .fixedSize()
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(meeting.tournament), \(meeting.round), \(meeting.date), \(model.home.familyName) \(meeting.home) – \(meeting.away) \(model.away.familyName)"))
    }
}

// MARK: - One player

private struct RivalryHalf: View {
    let player: StagePlayer
    let wins: Int?
    let isHome: Bool
    let ball: CGFloat
    let top: CGFloat
    let room: StageRoom
    let onTap: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let style = player.style
        Button(action: onTap) {
            Color.clear
                .overlay(alignment: isHome ? .topLeading : .topTrailing) {
                    VStack(alignment: isHome ? .leading : .trailing, spacing: 0) {
                        Text(verbatim: player.givenName).font(room.pick(Font.callout, roomy: .title2).weight(.semibold))
                        Text(verbatim: player.familyName).font(.stage(room.pick(27, roomy: 42))).tracking(-0.4)
                        Text(verbatim: wins.map { "\($0)" } ?? " ")
                            .font(.stage(room.pick(76, roomy: room.isTable ? 112 : 130), weight: .black))
                            .tracking(-3)
                            .monospacedDigit()
                            .contentTransition(.numericText(value: Double(wins ?? 0)))
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .padding(.top, top + 4)
                    .padding(.horizontal, room.pick(18, roomy: 28))
                }
                .overlay(alignment: isHome ? .bottomLeading : .bottomTrailing) {
                    PlayerBall(player: player)
                        .overlay { Circle().strokeBorder(style.ink.opacity(0.3), lineWidth: 2) }
                        .frame(width: ball, height: ball)
                        .padding(room.pick(18, roomy: 28))
                }
                .foregroundStyle(style.ink)
                .clipped()
                .background(Color(uiColor: colorScheme == .dark ? style.fill(on: .dark) : style.uiColor).ignoresSafeArea(edges: .horizontal))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.99))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [player.fullName, wins.map { "\($0)" }].compactMap { $0 }.joined(separator: ", ")))
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - The meetings in a line

/// Oldest to newest: a ball above the line for one player, below it for the other.
private struct Rope: View {
    let meetings: [Rivalry.Meeting]
    let home: PlayerStyle
    let away: PlayerStyle

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Canvas { context, size in
            let step = min(30, size.width / CGFloat(meetings.count))
            let ball = min(20, step * 0.82)
            let start = (size.width - step * CGFloat(meetings.count)) / 2
            context.fill(Path(CGRect(x: start, y: size.height / 2 - 0.5, width: step * CGFloat(meetings.count), height: 1)), with: .color(.secondary.opacity(0.5)))
            for (index, meeting) in meetings.enumerated() {
                let offset: CGFloat = switch meeting.winner {
                case .home: -(ball / 2 + 5)
                case .away: ball / 2 + 5
                case nil: 0
                }
                let frame = CGRect(x: start + step * (CGFloat(index) + 0.5) - ball / 2, y: size.height / 2 + offset - ball / 2, width: ball, height: ball)
                let style = meeting.winner == .home ? home : away
                let color = meeting.winner == nil ? Color.secondary : Color(uiColor: style.fill(on: colorScheme == .dark ? .dark : .light))
                context.fill(Path(ellipseIn: frame), with: .color(color))
            }
        }
        .frame(height: 56)
        .accessibilityHidden(true)
    }
}

private struct TallyRow: View {
    let tally: Rivalry.Tally
    let home: PlayerStyle
    let away: PlayerStyle
    let isRoomy: Bool

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text(verbatim: "\(tally.home)").foregroundStyle(tally.home < tally.away ? .secondary : .primary)
                Spacer()
                Text(verbatim: tally.id).font((isRoomy ? Font.body : .subheadline).weight(.medium)).foregroundStyle(.secondary)
                Spacer()
                Text(verbatim: "\(tally.away)").foregroundStyle(tally.away < tally.home ? .secondary : .primary)
            }
            .font(.stage(isRoomy ? 22 : 17))
            .monospacedDigit()
            GeometryReader { proxy in
                let share = CGFloat(tally.home) / CGFloat(max(1, tally.home + tally.away))
                let width = proxy.size.width - 3
                HStack(spacing: 3) {
                    if tally.home > 0 { Capsule().fill(fill(home)).frame(width: tally.away > 0 ? max(6, width * share) : nil) }
                    if tally.away > 0 { Capsule().fill(fill(away)) }
                }
            }
            .frame(height: isRoomy ? 10 : 8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(tally.id), \(tally.home) – \(tally.away)"))
    }

    private func fill(_ style: PlayerStyle) -> Color { Color(uiColor: style.fill(on: colorScheme == .dark ? .dark : .light)) }
}

private extension View {
    /// iOS 26 shades whatever is under the bar, which here is the players' own colours.
    @ViewBuilder func plainTopEdge() -> some View {
        if #available(iOS 26.0, *) { scrollEdgeEffectHidden(true, for: .top) } else { self }
    }
}
