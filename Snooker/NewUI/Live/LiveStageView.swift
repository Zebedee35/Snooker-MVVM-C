//
//  LiveStageView.swift
//  Snooker
//
//  Every table in play as a band of two colours. One is open, showing the
//  match frame by frame; touching another opens that one instead.
//

import SwiftUI

struct LiveStageView: View {
    @Bindable var model: LiveStageModel
    let onTournament: (String) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isRoomy = false

    private static let spacing: CGFloat = 3

    var body: some View {
        VStack(spacing: 0) {
            header
                .onGeometryChange(for: CGSize.self) { $0.size } action: { isRoomy = StageRoom($0).isRoomy }
            GeometryReader { proxy in
                if model.hasFailed {
                    ContentUnavailableView {
                        Text(L10n.Common.genericError)
                    } actions: {
                        Button(L10n.SeasonHub.retry) { model.refresh() }.buttonStyle(.borderedProminent)
                    }
                } else if !model.hasLoaded {
                    ProgressView().controlSize(.large).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if StageRoom(proxy.size).isWide, let match = model.selected, model.playing.count + model.others.count > 1 {
                    sideBySide(match, in: proxy.size)
                } else {
                    ScrollView {
                        VStack(spacing: Self.spacing) {
                            if model.playing.isEmpty {
                                LiveQuietView(model: model, size: proxy.size, onTournament: onTournament)
                            } else {
                                tables(in: proxy.size)
                            }
                            if !model.others.isEmpty { others(width: proxy.size.width) }
                        }
                    }
                    .refreshable { model.refresh() }
                }
            }
        }
        .background(Color(.systemBackground))
        .sensoryFeedback(.selection, trigger: model.selectedID) { old, new in old != nil && new != nil }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L10n.Tab.live)
                .font(.stage(isRoomy ? 44 : 30))
                .tracking(isRoomy ? -0.9 : -0.6)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: subtitle)
                .font((isRoomy ? Font.body : .subheadline).weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .contentTransition(.opacity)
                .animation(.default, value: subtitle)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private var subtitle: String {
        if let match = model.selected {
            let tournament = match.tournament.map { SeasonHubViewModel.names(for: $0).full }
            return [tournament, RoundName.localized(match.round)].compactMap { $0 }.joined(separator: " · ")
        }
        return model.hasLoaded && model.playing.isEmpty ? L10n.Live.empty : " "
    }

    // MARK: Tables

    private func tables(in size: CGSize) -> some View {
        let isRoomy = StageRoom(size).isRoomy
        let band: CGFloat = isRoomy ? 136 : 104, panel = FramePanel.height(isRoomy: isRoomy)
        let closed = CGFloat(model.playing.count - 1) * (band + Self.spacing)
        let stage = max(190, size.height - closed - panel)
        return ForEach(model.playing) { match in
            let isOpen = match.id == model.selectedID
            VStack(spacing: 0) {
                DuelCard(
                    duel: match.duel,
                    size: CGSize(width: size.width, height: isOpen ? stage : band),
                    originX: 0,
                    onOpen: { isOpen ? model.openMatch(match.id) : open(match.id) },
                    onPlayer: model.openPlayer,
                    note: isOpen ? match.stake : match.current.map { "\($0.home) – \($0.away)" }
                )
                if isOpen {
                    FramePanel(match: match, isFollowed: model.followed.contains(match.id),
                               onFollow: model.canFollow(match) ? { model.toggleFollow(match.id) } : nil, isRoomy: isRoomy)
                        .frame(height: panel)
                        .transition(.opacity)
                }
            }
            .clipped()
        }
    }

    /// On a wide window the open match keeps the stage, and everything else waits beside it.
    private func sideBySide(_ match: LiveMatch, in size: CGSize) -> some View {
        let side = min(400, size.width * 0.32), stage = size.width - side - Self.spacing
        let panel = FramePanel.height(isRoomy: true)
        return HStack(alignment: .top, spacing: Self.spacing) {
            ScrollView {
                VStack(spacing: 0) {
                    DuelCard(duel: match.duel, size: CGSize(width: stage, height: max(190, size.height - panel)), originX: 0,
                             onOpen: { model.openMatch(match.id) }, onPlayer: model.openPlayer, note: match.stake)
                    FramePanel(match: match, isFollowed: model.followed.contains(match.id),
                               onFollow: model.canFollow(match) ? { model.toggleFollow(match.id) } : nil, isRoomy: true)
                        .frame(height: panel)
                }
                .id(match.id)
                .transition(.opacity)
            }
            .frame(width: stage)
            .refreshable { model.refresh() }
            ScrollView {
                VStack(spacing: Self.spacing) {
                    ForEach(model.playing.filter { $0.id != match.id }) { other in
                        DuelCard(duel: other.duel, size: CGSize(width: side, height: 136), originX: 0, onOpen: { open(other.id) },
                                 onPlayer: model.openPlayer, note: other.current.map { "\($0.home) – \($0.away)" })
                    }
                    if !model.others.isEmpty { others(width: side) }
                }
            }
            .frame(width: side)
        }
    }

    private func open(_ id: String) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.82)) { model.selectedID = id }
    }

    private func others(width: CGFloat) -> some View {
        VStack(spacing: Self.spacing) {
            Text(L10n.LiveStage.otherMatches)
                .font(.headline.weight(.heavy))
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                .padding(.horizontal, 20)
            VStack(spacing: 0) {
                DuelRows(duels: model.others, width: width, height: width >= 700 ? 136 : 112, columns: width >= 700 ? 2 : 1,
                         onOpen: { duel in duel.isUndecided ? nil : { model.openMatch(duel.id) } }, onPlayer: model.openPlayer)
            }
        }
    }
}
