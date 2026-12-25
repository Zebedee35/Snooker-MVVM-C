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

    private static let bandHeight: CGFloat = 104
    private static let spacing: CGFloat = 3

    var body: some View {
        VStack(spacing: 0) {
            header
            GeometryReader { proxy in
                if model.hasFailed {
                    ContentUnavailableView {
                        Text(L10n.Common.genericError)
                    } actions: {
                        Button(L10n.SeasonHub.retry) { model.refresh() }.buttonStyle(.borderedProminent)
                    }
                } else if !model.hasLoaded {
                    ProgressView().controlSize(.large).frame(maxWidth: .infinity, maxHeight: .infinity)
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
                .font(.stage(30))
                .tracking(-0.6)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: subtitle)
                .font(.subheadline.weight(.medium))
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
        let closed = CGFloat(model.playing.count - 1) * (Self.bandHeight + Self.spacing)
        let stage = max(190, size.height - closed - FramePanel.height)
        return ForEach(model.playing) { match in
            let isOpen = match.id == model.selectedID
            VStack(spacing: 0) {
                DuelCard(
                    duel: match.duel,
                    size: CGSize(width: size.width, height: isOpen ? stage : Self.bandHeight),
                    originX: 0,
                    onOpen: { isOpen ? model.openMatch(match.id) : open(match.id) },
                    onPlayer: model.openPlayer,
                    note: isOpen ? match.stake : match.current.map { "\($0.home) – \($0.away)" }
                )
                if isOpen {
                    FramePanel(match: match, isFollowed: model.followed.contains(match.id),
                               onFollow: model.canFollow(match) ? { model.toggleFollow(match.id) } : nil)
                        .frame(height: FramePanel.height)
                        .transition(.opacity)
                }
            }
            .clipped()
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
            ForEach(model.others) { duel in
                DuelCard(duel: duel, size: CGSize(width: width, height: 112), originX: 0,
                         onOpen: duel.isUndecided ? nil : { model.openMatch(duel.id) }, onPlayer: model.openPlayer)
            }
        }
    }
}
