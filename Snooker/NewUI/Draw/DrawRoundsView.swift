//
//  DrawRoundsView.swift
//  Snooker
//
//  Every round of a tournament with all its matches: a page per round on a
//  phone, columns side by side where there is room. Also stands in for the
//  ring where a tournament doesn't form one.
//

import SwiftUI
import UIKit

struct DrawRoundsView: View {
    let title: String
    let rounds: [DuelGroup]
    let onMatch: (String) -> Void
    let onPlayer: (StagePlayer) -> Void

    @State private var shown: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(title: String, rounds: [DuelGroup], onMatch: @escaping (String) -> Void, onPlayer: @escaping (StagePlayer) -> Void) {
        self.title = title
        self.rounds = rounds
        self.onMatch = onMatch
        self.onPlayer = onPlayer
        // Opens on the round being played.
        let current = rounds.first { $0.duels.contains { $0.phase != .finished } } ?? rounds.last
        _shown = State(initialValue: current?.id)
    }

    var body: some View {
        GeometryReader { proxy in
            let room = proxy.stageRoom()
            let visible = room.isRoomy ? min(max(1, rounds.count), max(2, Int(proxy.size.width / 350))) : 1
            // Half open like a book, two columns keep clear of the fold.
            let start = 20 + (visible == 2 ? room.columnsInset : 0)
            let spacing: CGFloat = start > 20 ? 2 * StageFold.margin : 20
            let width = (proxy.size.width - start - 20 - spacing * CGFloat(visible - 1)) / CGFloat(visible)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: title)
                    .font(.stage(room.pick(26, roomy: 36)))
                    .tracking(-0.5)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, 20)
                    .padding(.top, 4)
                if rounds.isEmpty {
                    ContentUnavailableView { Text(L10n.Tournament.bracketEmpty) }
                } else {
                    if rounds.count > visible { names(visible: visible) }
                    ScrollView(.horizontal) {
                        LazyHStack(alignment: .top, spacing: spacing) {
                            ForEach(rounds) { round in
                                column(round, width: width, height: proxy.size.height, bottom: proxy.safeAreaInsets.bottom)
                                    .frame(width: width)
                            }
                        }
                        .scrollTargetLayout()
                    }
                    .contentMargins(.leading, start, for: .scrollContent)
                    .contentMargins(.trailing, 20, for: .scrollContent)
                    .scrollTargetBehavior(.viewAligned)
                    .scrollPosition(id: $shown, anchor: .leading)
                    .scrollIndicators(.hidden)
                    .padding(.top, 8)
                    .ignoresSafeArea(edges: .bottom)
                    .clipShape(SideClip())
                }
            }
        }
        .background(Color(.systemBackground))
        .sensoryFeedback(.selection, trigger: shown)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    /// Marks every round on screen, which may be several.
    private func names(visible: Int) -> some View {
        let first = min(rounds.firstIndex { $0.id == shown } ?? 0, rounds.count - visible)
        let onScreen = Set(rounds[first..<first + visible].map(\.id))
        return ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(rounds) { round in
                        let isShown = onScreen.contains(round.id)
                        Button {
                            withAnimation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.9)) { shown = round.id }
                        } label: {
                            Text(verbatim: RoundName.localized(round.id))
                                .font(.callout.weight(.bold))
                                .foregroundStyle(isShown ? Color(.systemBackground) : .primary)
                                .padding(.horizontal, 16)
                                .frame(minHeight: 44)
                                .background(isShown ? AnyShapeStyle(.primary) : AnyShapeStyle(Color(.secondarySystemFill)), in: Capsule())
                        }
                        .buttonStyle(PressStyle(scale: 0.95))
                        .accessibilityAddTraits(isShown ? .isSelected : [])
                        .id(round.id)
                    }
                }
                .padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden)
            .fixedSize(horizontal: false, vertical: true)
            .onAppear { if let shown { reader.scrollTo(shown, anchor: .center) } }
            .onChange(of: shown) { _, round in
                guard let round else { return }
                withAnimation(reduceMotion ? nil : .default) { reader.scrollTo(round, anchor: .center) }
            }
        }
        .padding(.top, 14)
    }

    private func column(_ round: DuelGroup, width: CGFloat, height: CGFloat, bottom: CGFloat) -> some View {
        ScrollView(.vertical) {
            LazyVStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text(verbatim: RoundName.localized(round.id)).font(.headline).accessibilityAddTraits(.isHeader)
                    Spacer()
                    if let frames = round.bestOf { Text(L10n.MatchDetail.bestOf(frames)).font(.subheadline).foregroundStyle(.secondary) }
                }
                .lineLimit(1)
                ForEach(round.duels) { duel in
                    VStack(alignment: .leading, spacing: 5) {
                        DuelCard(
                            duel: duel, size: CGSize(width: width, height: 96), originX: 0,
                            onOpen: duel.isUndecided ? nil : { onMatch(duel.id) }, onPlayer: onPlayer, rolls: false
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        if let date = duel.date {
                            Text(verbatim: AppDateFormatter.display(AppDateFormatter.Template.dayShortMonth).string(from: date))
                                .font(.footnote.weight(.medium)).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(.top, 8)
            .padding(.bottom, bottom + 24)
        }
        .scrollIndicators(.hidden)
    }
}

final class DrawRoundsController: UIHostingController<DrawRoundsView> {

    init(matches: [MatchDTO], title: String, onMatch: @escaping (HomeCellPresentation) -> Void, onPlayer: @escaping (PlayerDetailPresentation) -> Void) {
        super.init(rootView: DrawRoundsView(
            title: TournamentClassifier.isQualifier(title) ? title : EventName.names(for: title).full,
            rounds: Self.rounds(of: matches, title: title),
            onMatch: { id in
                guard let match = matches.first(where: { $0.id == id }) else { return }
                var presentation = HomeCellPresentation(match: match)
                presentation.tournamentName = presentation.tournamentName ?? title
                onMatch(presentation)
            },
            onPlayer: { player in
                guard let match = matches.first(where: { $0.homePlayerId == player.id || $0.awayPlayerId == player.id }) else { return }
                let cell = HomeCellPresentation(match: match)
                onPlayer(match.homePlayerId == player.id ? cell.homePlayerDetailPresentation() : cell.awayPlayerDetailPresentation())
            }
        ))
        hidesBottomBarWhenPushed = true
        navigationItem.largeTitleDisplayMode = .never
        let clear = UINavigationBarAppearance()
        clear.configureWithTransparentBackground()
        navigationItem.standardAppearance = clear
        navigationItem.scrollEdgeAppearance = clear
    }

    @MainActor required dynamic init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }

    private static func rounds(of matches: [MatchDTO], title: String) -> [DuelGroup] {
        if let draw = Draw(matches: matches) {
            return draw.allRounds(namesContenders: !TournamentDaysViewModel.redrawsEveryRound(title))
        }
        // Not a knockout: rounds and matches in the order they are played.
        return Dictionary(grouping: matches, by: \.round)
            .map { round, matches in
                (order: matches.compactMap(\.fixtureNumber).min() ?? .max,
                 group: DuelGroup(id: round, bestOf: matches.lazy.compactMap(\.numberOfFrames).first,
                                  duels: matches.sorted { ($0.fixtureNumber ?? .max, $0.startDateTime ?? "") < ($1.fixtureNumber ?? .max, $1.startDateTime ?? "") }.map { Duel(match: $0) }))
            }
            .sorted { ($0.order, $0.group.id) < ($1.order, $1.group.id) }
            .map(\.group)
    }
}

/// Cuts at the sides only, so nothing shows under a bar there while rows still run to the bottom.
nonisolated private struct SideClip: Shape {
    func path(in rect: CGRect) -> Path { Path(rect.insetBy(dx: 0, dy: -200)) }
}
