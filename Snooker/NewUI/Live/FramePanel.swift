//
//  FramePanel.swift
//  Snooker
//
//  The frame on the table in big numbers, and the whole match as bars: up for
//  the first player, down for the second, as long as the frame was one-sided.
//  A finger along the bars reads any frame.
//

import SwiftUI

struct FramePanel: View {
    static func height(isRoomy: Bool) -> CGFloat { isRoomy ? 290 : 208 }

    let match: LiveMatch
    let isFollowed: Bool
    /// Nil when the match can't be followed.
    let onFollow: (() -> Void)?
    var isRoomy = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The frame under the finger.
    @State private var inspected: Int?
    @State private var release: Task<Void, Never>?

    private var shown: LiveFrame? {
        match.frames.first { $0.number == inspected } ?? match.current ?? match.frames.last
    }
    private var isShowingTable: Bool { shown != nil && shown == match.current }

    var body: some View {
        VStack(spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                PointsLabel(points: shown?.home ?? 0, frame: shown?.number, best: shown?.homeBreak ?? 0, isHome: true, isLive: isShowingTable, isRoomy: isRoomy)
                    .frame(maxWidth: .infinity, alignment: .leading)
                middle
                PointsLabel(points: shown?.away ?? 0, frame: shown?.number, best: shown?.awayBreak ?? 0, isHome: false, isLive: isShowingTable, isRoomy: isRoomy)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .frame(height: isRoomy ? 104 : 74)
            bars
        }
        .padding(.horizontal, isRoomy ? 28 : 18)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background(Color(.systemBackground))
        .sensoryFeedback(.selection, trigger: inspected) { _, new in new != nil }
        .sensoryFeedback(.impact(weight: .medium), trigger: match.duel.home.score + match.duel.away.score)
    }

    private var middle: some View {
        VStack(spacing: 6) {
            HStack(spacing: 5) {
                if isShowingTable, match.duel.phase == .live { LiveDot() }
                Text(shown.map { L10n.LiveStage.frame($0.number) } ?? " ")
                    .contentTransition(.numericText())
            }
            .font((isRoomy ? Font.title3 : .subheadline).weight(.bold))
            .monospacedDigit()
            if let onFollow {
                Button(action: onFollow) {
                    HStack(spacing: 5) {
                        Image(systemName: isFollowed ? "bell.fill" : "bell")
                            .contentTransition(.symbolEffect(.replace))
                        Text(isFollowed ? L10n.LiveStage.following : L10n.LiveStage.follow)
                    }
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(isFollowed ? Color(.systemBackground) : .primary)
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .background(isFollowed ? AnyShapeStyle(.primary) : AnyShapeStyle(Color(.systemGray5)), in: Capsule())
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle(scale: 0.94))
                .accessibilityHint(L10n.LiveStage.followHint)
                .padding(.vertical, -6)
            }
        }
        .fixedSize()
    }

    // MARK: Bars

    private var slots: Int { max(match.bestOf ?? 0, match.frames.count, 1) }

    private var bars: some View {
        GeometryReader { proxy in
            let gap: CGFloat = slots > 21 ? 2 : 4
            let width = (proxy.size.width - CGFloat(slots - 1) * gap) / CGFloat(slots)
            HStack(spacing: gap) {
                ForEach(1...slots, id: \.self) { number in
                    FrameBar(
                        frame: match.frames.first { $0.number == number },
                        isLive: match.current?.number == number,
                        isDimmed: inspected != nil && inspected != number,
                        homeStyle: match.duel.home.player?.style ?? .table,
                        awayStyle: match.duel.away.player?.style ?? .table
                    )
                    .frame(width: width)
                }
            }
            .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.75), value: match.frames)
            .animation(.easeOut(duration: 0.15), value: inspected)
            .contentShape(Rectangle())
            .onTapGesture { inspect(at: $0.x, step: width + gap); letGo(after: 2.5) }
            .simultaneousGesture(
                DragGesture(minimumDistance: 6)
                    .onChanged { value in
                        // Leave vertical drags to the page.
                        guard inspected != nil && release == nil || abs(value.translation.width) > abs(value.translation.height) else { return }
                        release?.cancel()
                        release = nil
                        inspect(at: value.location.x, step: width + gap)
                    }
                    .onEnded { _ in letGo(after: 0.6) }
            )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.LiveStage.framesLabel(match.duel.home.player?.fullName ?? L10n.Common.tbd, match.duel.away.player?.fullName ?? L10n.Common.tbd))
        .accessibilityValue(shown.map { "\(L10n.LiveStage.frame($0.number)), \($0.home) – \($0.away)" } ?? "")
        .accessibilityAdjustableAction { direction in
            guard let number = shown?.number else { return }
            let target = direction == .increment ? number + 1 : number - 1
            if match.frames.contains(where: { $0.number == target }) { inspected = target }
        }
    }

    private func inspect(at x: CGFloat, step: CGFloat) {
        guard let last = match.frames.last?.number else { return }
        inspected = min(last, max(1, Int(x / step) + 1))
    }

    /// Back to the table, a moment after the finger is gone.
    private func letGo(after seconds: Double) {
        release?.cancel()
        release = Task {
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            inspected = nil
            release = nil
        }
    }
}

// MARK: - Points

/// Points in the frame. While it is being played, what was just scored floats up.
private struct PointsLabel: View {
    let points: Int
    let frame: Int?
    let best: Int
    let isHome: Bool
    let isLive: Bool
    let isRoomy: Bool

    private struct Reading: Equatable { let points: Int, frame: Int?, isLive: Bool }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var gain: (id: UUID, points: Int)?

    var body: some View {
        VStack(alignment: isHome ? .leading : .trailing, spacing: 0) {
            Text(verbatim: "\(points)")
                .font(.stage(isRoomy ? 66 : 44, weight: .black))
                .monospacedDigit()
                .tracking(-1)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText(value: Double(points)))
                .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.9), value: points)
            Group {
                if let gain, isLive {
                    Text(verbatim: "+\(gain.points)")
                        .foregroundStyle(.red)
                        .id(gain.id)
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                } else {
                    Text(best > 0 ? L10n.Live.currentBreak(best) : " ").foregroundStyle(.secondary)
                }
            }
            .font((isRoomy ? Font.callout : .footnote).weight(.bold))
            .monospacedDigit()
            .lineLimit(1)
        }
        .onChange(of: Reading(points: points, frame: frame, isLive: isLive)) { old, new in
            // Only points added to the same frame; reading other frames isn't scoring.
            guard old.isLive, new.isLive, old.frame == new.frame, new.points > old.points else { return }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { gain = (UUID(), new.points - old.points) }
        }
        .task(id: gain?.id) {
            guard gain != nil else { return }
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { withAnimation { gain = nil } }
        }
    }
}

private struct LiveDot: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Circle()
            .fill(.red)
            .frame(width: 8, height: 8)
            .phaseAnimator([1, 0.35]) { dot, opacity in
                dot.opacity(reduceMotion ? 1 : opacity)
            } animation: { _ in .easeInOut(duration: 0.8) }
            .accessibilityLabel(L10n.MatchStatus.live)
    }
}

// MARK: - One frame

private struct FrameBar: View {
    let frame: LiveFrame?
    let isLive: Bool
    let isDimmed: Bool
    let homeStyle: PlayerStyle
    let awayStyle: PlayerStyle

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { proxy in
            let half = proxy.size.height / 2 - 2
            ZStack(alignment: .top) {
                Rectangle().fill(Color(.systemGray4)).frame(height: 2).offset(y: half + 1)
                if let frame, frame.home != frame.away {
                    let isHome = frame.home > frame.away
                    let style = isHome ? homeStyle : awayStyle
                    let best = isHome ? frame.homeBreak : frame.awayBreak
                    let showsBreak = best > 0 && proxy.size.width >= 22
                    // 100 points clear, or more, fills the height.
                    let length = max(showsBreak ? (proxy.size.width >= 40 ? 24 : 18) : 5, min(1, CGFloat(abs(frame.home - frame.away)) / 100) * half)
                    RoundedRectangle(cornerRadius: min(4, proxy.size.width / 3), style: .continuous)
                        .fill(Color(uiColor: style.fill(on: colorScheme == .dark ? .dark : .light)))
                        .opacity(isLive ? 0.55 : 1)
                        .overlay(alignment: isHome ? .top : .bottom) {
                            if showsBreak {
                                Text(verbatim: "\(best)")
                                    .font(.system(size: proxy.size.width >= 40 ? 15 : 11, weight: .heavy))
                                    .monospacedDigit()
                                    .minimumScaleFactor(0.7)
                                    .foregroundStyle(style.ink)
                                    .padding(.vertical, 3)
                            }
                        }
                        .frame(height: length)
                        .offset(y: isHome ? half - length : half + 4)
                }
            }
            .opacity(isDimmed ? 0.3 : 1)
        }
    }
}
