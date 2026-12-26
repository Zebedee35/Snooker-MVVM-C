//
//  PlayerStageView.swift
//  Snooker
//
//  A player alone on stage: their colour, their place in the world, their
//  face as a ball that rolls when the page is swiped to the next player.
//

import SwiftUI

struct PlayerStageView: View {
    @Bindable var model: PlayerStageModel
    let onMatch: (PlayerMatchDTO) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            // The whole screen: a page keeps its own content clear of the bars.
            let room = proxy.stageRoom(adding: proxy.safeAreaInsets)
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(model.pages) { page in
                        PlayerPage(page: page, model: model, room: room, insets: proxy.safeAreaInsets, onStep: step, onMatch: onMatch)
                            .frame(width: room.size.width, height: room.size.height)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $model.currentID)
            .scrollIndicators(.hidden)
            .scrollDisabled(model.pages.count < 2)
            .ignoresSafeArea()
        }
        .background(Color(.systemBackground))
        .sensoryFeedback(.selection, trigger: model.currentID)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func step(to id: String) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.86)) { model.currentID = id }
    }
}

// MARK: - One player

private struct PlayerPage: View {
    let page: PlayerStageModel.Page
    let model: PlayerStageModel
    let room: StageRoom
    let insets: EdgeInsets
    let onStep: (String) -> Void
    let onMatch: (PlayerMatchDTO) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var style: PlayerStyle { page.player.style }
    private var background: Color { Color(uiColor: colorScheme == .dark ? style.fill(on: .dark) : style.uiColor) }
    private var size: CGSize { room.size }
    private var clear: CGFloat { size.width - insets.leading - insets.trailing }
    /// How wide the player stands beside their results.
    private var stage: CGFloat { room.firstSide(size.width - insets.trailing - min(640, clear * 0.52) - 24) }
    /// How wide the text runs.
    private var column: CGFloat { room.isWide ? size.width - insets.trailing - stage - 24 : min(clear, room.pick(640, roomy: 720)) }

    var body: some View {
        Group {
            if room.isWide {
                // The player stays on stage while their results scroll beside them.
                HStack(spacing: 0) {
                    hero(in: CGSize(width: stage - insets.leading, height: size.height))
                        .padding(.leading, insets.leading)
                        .frame(width: stage, height: size.height)
                    ScrollView(.vertical) {
                        LazyVStack(alignment: .leading, spacing: 44) {
                            form
                            years
                        }
                        .frame(width: column, alignment: .leading)
                        .padding(.top, insets.top + 24)
                        .padding(.bottom, insets.bottom + 32)
                    }
                    .frame(width: column + 24, alignment: .leading)
                    .padding(.trailing, insets.trailing)
                }
            } else if room.isTable {
                VStack(spacing: 0) {
                    let half = CGSize(width: clear, height: room.stageHeight(size.height))
                    hero(in: half).frame(width: half.width, height: half.height)
                    ScrollView(.vertical) {
                        LazyVStack(alignment: .leading, spacing: 36) {
                            form
                            years
                        }
                        .frame(maxWidth: column, alignment: .leading)
                        .frame(maxWidth: .infinity)
                        .padding(.top, StageFold.margin + 4)
                        .padding(.bottom, insets.bottom + 32)
                    }
                    .clipped()
                }
                .padding(.leading, insets.leading)
                .padding(.trailing, insets.trailing)
            } else {
                ScrollView(.vertical) {
                    // Lazy, so that swiping to a player only has to build what is on screen.
                    LazyVStack(alignment: .leading, spacing: 36) {
                        hero(in: CGSize(width: clear, height: size.height))
                        form
                        years
                    }
                    .frame(maxWidth: column, alignment: .leading)
                    .frame(maxWidth: .infinity)
                    .padding(.leading, insets.leading)
                    .padding(.trailing, insets.trailing)
                    .padding(.bottom, insets.bottom + 32)
                }
            }
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(style.ink)
        .background(background)
        .task { await model.loadForm(of: page.id) }
    }

    // MARK: Hero

    private func hero(in size: CGSize) -> some View {
        // Standing on a table there is width but little height: the name goes beside the face.
        let isBeside = room.isTable
        let ball = isBeside ? min(size.width * 0.38, size.height - insets.top - StageFold.margin - 72)
            : min(size.width * 0.76, size.height * (room.isWide ? 0.42 : 0.36), room.pick(420, roomy: 480))
        let rest = insets.leading + (isBeside ? size.width * 0.25 : size.width / 2)
        let layout = isBeside ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
        return layout {
            ZStack {
                if let rank = page.details.rank {
                    Text(verbatim: "\(rank)")
                        .font(.system(size: rank > 99 ? size.height * 0.24 : size.height * 0.36, weight: .black).width(.expanded))
                        .tracking(-8)
                        .lineLimit(1)
                        .minimumScaleFactor(0.4)
                        .opacity(0.16)
                        .offset(y: -ball * (isBeside ? 0.46 : 0.3))
                }
                PlayerBall(player: page.player)
                    .overlay { Circle().strokeBorder(style.ink.opacity(0.3), lineWidth: 2.5) }
                    .frame(width: ball, height: ball)
                    .visualEffect { [reduceMotion] content, proxy in
                        // Rolls exactly as far as it travels across the screen.
                        let middle = proxy.frame(in: .scrollView(axis: .horizontal)).midX
                        let room = proxy.bounds(of: .scrollView(axis: .horizontal))?.width ?? 0
                        let travelled = room > 0 && !reduceMotion ? middle - rest : 0
                        return content.rotationEffect(.radians(travelled * 2 / max(1, proxy.size.width)))
                    }
                    .padding(.top, isBeside ? 40 : ball * 0.3)
            }
            .frame(width: isBeside ? size.width * 0.5 : size.width)
            .padding(.top, insets.top + 4)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: page.player.givenName).font(room.pick(Font.title2, roomy: .title).weight(.medium))
                    Text(verbatim: page.player.familyName)
                        .font(.stage(room.pick(62, roomy: 84), weight: .black))
                        .tracking(-2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.4)
                    Text(verbatim: facts)
                        .font(room.pick(Font.callout, roomy: .title3).weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 8)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: spoken))
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 22)
                .padding(.top, 18)

                // Above the ranking there is no height for these, and its list does the same.
                if model.pages.count > 1, size.height >= 440 || isBeside { neighbours }
            }
            .padding(.top, isBeside ? insets.top : 0)
        }
    }

    private var facts: String {
        [
            [page.details.flagEmoji, page.details.country].compactMap { $0 }.joined(separator: " "),
            page.details.age.map { L10n.PlayerStage.age($0) } ?? "",
            page.details.turnedPro.map { L10n.PlayerStage.proSince("\($0)") } ?? ""
        ].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var spoken: String {
        [page.player.fullName, page.details.rank.map { "\(L10n.Ranking.title) \($0)" }, facts].compactMap { $0 }.joined(separator: ", ")
    }

    private var neighbours: some View {
        HStack {
            if let previous = model.neighbour(of: page.id, by: -1) {
                Button { onStep(previous.id) } label: { Label { Text(verbatim: previous.player.familyName) } icon: { Image(systemName: "chevron.left") } }
            }
            Spacer()
            if let next = model.neighbour(of: page.id, by: 1) {
                Button { onStep(next.id) } label: {
                    HStack(spacing: 6) { Text(verbatim: next.player.familyName); Image(systemName: "chevron.right") }
                }
            }
        }
        .font(.callout.weight(.bold))
        .buttonStyle(PressStyle(scale: 0.95))
        .frame(minHeight: 44)
        .padding(.horizontal, 22)
        .padding(.top, 10)
    }

    // MARK: Form

    @ViewBuilder private var form: some View {
        switch model.forms[page.id] {
        case .loaded(let form):
            VStack(alignment: .leading, spacing: 22) {
                heading(form.played == 0 && form.runs.isEmpty ? L10n.Player.noRecentMatches
                    : form.played < 3 ? L10n.Player.recentMatches : L10n.PlayerStage.form(form.wins, form.played))
                ForEach(form.runs) { RunRow(run: $0, ink: style.ink, width: column - 44, largest: room.pick(62, roomy: 84), onMatch: onMatch) }
            }
            .padding(.horizontal, 22)
            .transition(.opacity)
        case .failed:
            VStack(alignment: .leading, spacing: 12) {
                Text(L10n.Common.genericError).font(.callout.weight(.semibold))
                Button { Task { await model.loadForm(of: page.id) } } label: {
                    Text(L10n.SeasonHub.retry)
                        .font(.callout.weight(.bold))
                        .foregroundStyle(background)
                        .padding(.horizontal, 20)
                        .frame(height: 44)
                        .background(style.ink, in: Capsule())
                }
                .buttonStyle(PressStyle(scale: 0.95))
            }
            .padding(.horizontal, 22)
        case .loading, nil:
            ProgressView().tint(style.ink).frame(maxWidth: .infinity, minHeight: 120)
        }
    }

    private func heading(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.stage(room.pick(22, roomy: 30)))
            .tracking(-0.4)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: Years

    @ViewBuilder private var years: some View {
        if let age = page.details.age, let professional = page.details.yearsAsPro, age > 0, (1...age).contains(professional) {
            VStack(alignment: .leading, spacing: 16) {
                heading(L10n.PlayerStage.yearsTitle(Int((Double(professional) / Double(age) * 100).rounded())))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 13), spacing: 7) {
                    ForEach(0..<age, id: \.self) { year in
                        Circle()
                            .strokeBorder(style.ink, lineWidth: 2)
                            .background { if year >= age - professional { Circle().fill(style.ink) } }
                            .aspectRatio(1, contentMode: .fit)
                            .scrollTransition(axis: .vertical) { [reduceMotion] ball, phase in
                                ball.scaleEffect(phase.isIdentity || reduceMotion ? 1 : 0.3)
                            }
                    }
                }
                Text(L10n.PlayerStage.yearsNote).font(.callout.weight(.medium)).opacity(0.85)
            }
            .padding(.horizontal, 22)
            .accessibilityElement(children: .combine)
        }
    }
}

// MARK: - One tournament

/// Everyone met on the way, in order. Tapping a face opens that match.
private struct RunRow: View {
    let run: PlayerRun
    let ink: Color
    let width: CGFloat
    /// The most room one opponent takes.
    let largest: CGFloat
    let onMatch: (PlayerMatchDTO) -> Void

    var body: some View {
        let slot = min(largest, width / CGFloat(max(1, run.stops.count)))
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: run.tournament).font((largest > 62 ? Font.title3 : .headline).weight(.bold))
                Spacer(minLength: 8)
                Text(verbatim: run.date).font(.footnote.weight(.semibold)).opacity(0.8)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            HStack(alignment: .top, spacing: 0) {
                ForEach(run.stops) { stop in
                    Button { onMatch(stop.match) } label: { face(stop, side: min(largest - 12, slot - 6)).frame(width: slot, alignment: .leading) }
                        .buttonStyle(PressStyle(scale: 0.92))
                        .accessibilityLabel(Text(verbatim: spoken(stop)))
                }
            }
        }
    }

    private func face(_ stop: PlayerRun.Stop, side: CGFloat) -> some View {
        VStack(spacing: 3) {
            Group {
                if let opponent = stop.opponent {
                    PlayerBall(player: opponent)
                } else {
                    Circle().strokeBorder(ink.opacity(0.5), lineWidth: 2)
                }
            }
            .opacity(stop.hasWon == false ? 0.6 : 1)
            .overlay { Circle().strokeBorder(ink.opacity(stop.hasWon == true ? 0.9 : 0.3), lineWidth: 2) }
            .frame(width: side, height: side)
            .overlay(alignment: .topTrailing) {
                if stop.isTitle { Image(systemName: "trophy.fill").font(.caption.weight(.bold)).offset(x: 8, y: -8) }
            }
            if stop.isPlayed {
                Text(verbatim: "\(stop.own)–\(stop.theirs)")
                    .font((side > 60 ? Font.callout : .footnote).weight(stop.hasWon == true ? .heavy : .medium))
                    .monospacedDigit()
            }
            Text(verbatim: stop.opponent?.familyName ?? L10n.Common.tbd).font((side > 60 ? Font.footnote : .caption2).weight(.medium))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(width: side)
    }

    private func spoken(_ stop: PlayerRun.Stop) -> String {
        [stop.round, stop.opponent?.fullName ?? L10n.Common.tbd, stop.isPlayed ? "\(stop.own) – \(stop.theirs)" : nil].compactMap { $0 }.joined(separator: ", ")
    }
}
