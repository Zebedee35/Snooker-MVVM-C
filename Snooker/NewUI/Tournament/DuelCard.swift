//
//  DuelCard.swift
//  Snooker
//
//  A match as two colours pushing against each other: every frame won moves
//  the border. Side by side, or one above the other when a single match has
//  a large screen to itself.
//

import SwiftUI

struct DuelCard: View {
    let duel: Duel
    let size: CGSize
    /// The card's left edge on the page.
    let originX: CGFloat
    /// Nil when there is nothing behind the card yet.
    let onOpen: (() -> Void)?
    let onPlayer: (StagePlayer) -> Void
    /// Under the score of a match in play, in place of "Live".
    var note: String?
    /// Off where a card can rest anywhere on the page, not just in one place.
    var rolls = true
    /// The only match on a large screen: one player above the other, if the card is high enough.
    var isAlone = false
    /// How far the colours run on below the card, under a bar.
    var bleed: CGFloat = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasSettled = false

    private var isStacked: Bool { isAlone && size.height > size.width * 0.95 }
    private var isCompact: Bool { !isStacked && size.height < 170 }
    /// High enough for the score to stand between the names and the balls.
    private var isTall: Bool { size.height > size.width * 0.86 }
    /// Type grows with cards larger than any iPhone has.
    private var scale: CGFloat { isCompact ? 1 : Self.scale(width: size.width, height: isStacked ? size.height / 2 : size.height) }
    private var lean: CGFloat { hasSettled || reduceMotion ? CGFloat(duel.lean) : 0 }

    static func scale(width: CGFloat, height: CGFloat) -> CGFloat { min(1.7, max(1, min(width / 440, height / 270))) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Button { onOpen?() } label: { halves }
                .buttonStyle(PressStyle(scale: 0.985))
                .disabled(onOpen == nil)
            plate
                .position(plateCenter)
                .allowsHitTesting(false)
        }
        .frame(width: size.width, height: size.height + bleed)
        .onAppear {
            guard !hasSettled else { return }
            withAnimation(.spring(response: 0.7, dampingFraction: 0.68).delay(0.12)) { hasSettled = true }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.7), value: duel)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spokenLabel))
        .accessibilityAddTraits(onOpen == nil ? [] : .isButton)
        .accessibilityAction { onOpen?() }
        .accessibilityActions {
            ForEach([duel.home.player, duel.away.player].compactMap { $0 }, id: \.id) { player in
                Button { onPlayer(player) } label: { Text(verbatim: player.fullName) }
            }
        }
    }

    // MARK: Halves

    private var halves: some View {
        let gap: CGFloat = 3
        return Group {
            if isStacked {
                let first = (size.height - gap) / 2 + lean * size.height * 0.12
                VStack(spacing: gap) {
                    half(duel.home, isHome: true, in: CGSize(width: size.width, height: first))
                    half(duel.away, isHome: false, in: CGSize(width: size.width, height: size.height - gap - first))
                }
            } else {
                let first = (size.width - gap) / 2 + lean * size.width * 0.13
                HStack(spacing: gap) {
                    half(duel.home, isHome: true, in: CGSize(width: first, height: size.height))
                    half(duel.away, isHome: false, in: CGSize(width: size.width - gap - first, height: size.height))
                }
            }
        }
        .contentShape(Rectangle())
    }

    private func half(_ side: DuelSide, isHome: Bool, in area: CGSize) -> some View {
        let runsOn = !isStacked || !isHome
        return DuelHalf(
            side: side, isHome: isHome, isStacked: isStacked, isCompact: isCompact,
            ballSide: min(ballSide * (1 + (isHome ? lean : -lean) * 0.18), isTall && !isStacked ? area.width - 36 * scale : .infinity),
            hasLost: duel.hasLost(side), edges: originX...(originX + size.width), scale: scale, canRoll: rolls,
            bleed: runsOn ? bleed : 0, onPlayer: onPlayer
        )
        .frame(width: area.width, height: area.height + (runsOn ? bleed : 0))
    }

    private var ballSide: CGFloat {
        if isStacked { return min(size.height * 0.31, size.width * 0.48) }
        return isTall ? min(size.height * 0.42, size.width / 2 - 36 * scale) : min(size.height * 0.52, size.width * 0.36)
    }

    // MARK: Score

    private var plateCenter: CGPoint {
        if isStacked { return CGPoint(x: size.width / 2, y: size.height / 2 + lean * size.height * 0.12) }
        // Halfway from the names down to the balls.
        let between = (size.height - ballSide + 44 * scale) / 2
        return CGPoint(x: size.width / 2 + lean * size.width * 0.13,
                       y: isCompact ? size.height * 0.64 : isTall ? between : min(size.height * 0.6, 116 * scale))
    }

    private var plate: some View {
        VStack(spacing: 3) {
            if duel.showsScore {
                HStack(spacing: isCompact ? 5 : 8) {
                    Text(verbatim: "\(duel.home.score)").contentTransition(.numericText(value: Double(duel.home.score)))
                    Text(verbatim: "–").opacity(0.45)
                    Text(verbatim: "\(duel.away.score)").contentTransition(.numericText(value: Double(duel.away.score)))
                }
                .font(.stage(isCompact ? 19 : 30 * scale))
                .monospacedDigit()
            } else {
                Text(verbatim: duel.date.map { AppDateFormatter.display(AppDateFormatter.Template.time).string(from: $0) } ?? L10n.Common.tbd)
                    .font(.stage(isCompact ? 14 : 19 * scale))
            }
            switch duel.phase {
            case .live:
                Text(verbatim: note ?? L10n.MatchStatus.live)
                    .font((scale > 1.2 ? Font.callout : .caption).weight(.bold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(note == nil ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
            case .paused(let label):
                Text(verbatim: label).font((scale > 1.2 ? Font.callout : .caption).weight(.bold)).foregroundStyle(.secondary)
            case .upcoming, .finished:
                EmptyView()
            }
        }
        .lineLimit(1)
        .foregroundStyle(.primary)
        .padding(.horizontal, isCompact ? 10 : 16)
        .padding(.vertical, isCompact ? 6 : 10)
        .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: isCompact ? 10 : 14, style: .continuous))
    }

    private var spokenLabel: String {
        func name(_ side: DuelSide) -> String {
            if let player = side.player { return player.fullName }
            return side.candidates.isEmpty ? L10n.Common.tbd : side.candidates.map(\.fullName).joined(separator: " / ")
        }
        var parts = [name(duel.home), name(duel.away)]
        if duel.showsScore { parts.append("\(duel.home.score) – \(duel.away.score)") }
        switch duel.phase {
        case .live: parts += [L10n.MatchStatus.live, note].compactMap { $0 }
        case .paused(let label): parts.append(label)
        case .finished: parts.append(L10n.MatchStatus.completed)
        case .upcoming:
            if let date = duel.date { parts.append(AppDateFormatter.display(AppDateFormatter.Template.time).string(from: date)) }
        }
        return parts.joined(separator: ", ")
    }
}

// MARK: - One player's half

struct DuelHalf: View {
    let side: DuelSide
    let isHome: Bool
    var isStacked = false
    let isCompact: Bool
    let ballSide: CGFloat
    let hasLost: Bool
    /// Left and right edge of the card on the page.
    let edges: ClosedRange<CGFloat>
    var scale: CGFloat = 1
    var canRoll = true
    var bleed: CGFloat = 0
    let onPlayer: (StagePlayer) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var inset: CGFloat { isCompact ? 14 : 18 * scale }
    private var style: PlayerStyle { side.player?.style ?? .table }

    var body: some View {
        // Stacked, the two halves mirror each other around the score.
        let nameAlignment: Alignment = isStacked ? (isHome ? .topLeading : .bottomTrailing) : (isHome ? .topLeading : .topTrailing)
        let ballAlignment: Alignment = isStacked ? (isHome ? .trailing : .leading) : (isHome ? .bottomLeading : .bottomTrailing)

        let color = Color(uiColor: colorScheme == .dark ? style.fill(on: .dark) : style.uiColor)

        Rectangle()
            .fill(color)
            .overlay(alignment: ballAlignment) {
                ball
                    .padding(.horizontal, inset)
                    .padding(.vertical, isCompact ? 8 : inset)
            }
            .overlay(alignment: nameAlignment) {
                name
                    .padding(.horizontal, inset)
                    .padding(.vertical, isCompact ? 10 : inset)
            }
            .foregroundStyle(style.ink)
            .clipped()
            .padding(.bottom, bleed)
            .background(color)
    }

    @ViewBuilder private var ball: some View {
        if let player = side.player {
            // The edge the ball rests against; however far it is from there, it has rolled.
            let isTrailing = isStacked == isHome
            let rest = isTrailing ? edges.upperBound - inset : edges.lowerBound + inset
            let rolls = canRoll && !reduceMotion
            PlayerBall(player: player)
                .saturation(hasLost ? 0.15 : 1)
                // Without a photo the ball has the colour of the half it lies on.
                .overlay { Circle().strokeBorder(style.ink.opacity(0.3), lineWidth: isCompact ? 1.5 : 2) }
                .frame(width: ballSide, height: ballSide)
                .visualEffect { content, proxy in
                    let diameter = proxy.size.width
                    let left = proxy.bounds(of: .scrollView(axis: .horizontal)).map { -$0.minX }
                    let travelled = left.map { (isTrailing ? $0 + diameter : $0) - rest } ?? 0
                    return content.rotationEffect(.radians(rolls && diameter > 0 ? travelled * 2 / diameter : 0))
                }
                .contentShape(Circle())
                .highPriorityGesture(TapGesture().onEnded { onPlayer(player) })
        } else if !side.candidates.isEmpty {
            CandidateBalls(players: side.candidates).frame(width: ballSide, height: ballSide)
        } else {
            Circle().strokeBorder(style.ink.opacity(0.5), lineWidth: 2.5).frame(width: ballSide, height: ballSide)
        }
    }

    private var name: some View {
        VStack(alignment: isHome ? .leading : .trailing, spacing: 0) {
            if let player = side.player {
                if !isCompact, !player.givenName.isEmpty {
                    Text(verbatim: player.givenName).font((scale > 1.2 ? Font.title2 : .callout).weight(.semibold))
                }
                Text(verbatim: player.familyName).font(.stage(isCompact ? 17 : (isStacked ? 40 : 27) * scale)).tracking(-0.4)
            } else if side.candidates.count == 2, !isCompact {
                ForEach(side.candidates, id: \.id) { Text(verbatim: $0.familyName).font(.stage(18 * scale)) }
            } else {
                Text(verbatim: side.candidates.isEmpty ? L10n.Common.tbd
                    : side.candidates.count == 2 ? side.candidates.map(\.familyName).joined(separator: " / ")
                    : L10n.Draw.candidates(side.candidates.count))
                    .font(.stage(isCompact ? 15 : 22 * scale))
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.55)
        .opacity(hasLost ? 0.72 : 1)
    }
}

/// Everyone who may still turn up: faces while they fit, colours beyond that.
private struct CandidateBalls: View {
    let players: [StagePlayer]

    var body: some View {
        GeometryReader { proxy in
            let columns = players.count <= 4 ? 2 : players.count <= 9 ? 3 : 4
            let face = (proxy.size.width - CGFloat(columns - 1) * 4) / CGFloat(columns)
            if players.count <= columns * columns, face >= 26 {
                let rows = (players.count + columns - 1) / columns
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(0..<rows, id: \.self) { row in
                        HStack(spacing: 4) {
                            ForEach(players[(row * columns)..<min(players.count, (row + 1) * columns)], id: \.id) {
                                PlayerBall(player: $0).frame(width: face, height: face)
                            }
                        }
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottom)
            } else {
                Canvas { context, size in
                    let hub = CGPoint(x: size.width / 2, y: size.height / 2), slice = 2 * Double.pi / Double(players.count)
                    // Two names read left to right, so their halves do too.
                    let start = players.count == 2 ? Double.pi / 2 : -.pi / 2
                    for (index, player) in players.enumerated() {
                        var path = Path()
                        path.move(to: hub)
                        path.addArc(center: hub, radius: size.width / 2, startAngle: .radians(Double(index) * slice + start),
                                    endAngle: .radians(Double(index + 1) * slice + start), clockwise: false)
                        context.fill(path, with: .color(player.style.color))
                    }
                }
            }
        }
    }
}
