//
//  TournamentDaysView.swift
//  Snooker
//
//  A tournament day by day. Swiping between days rolls the players in and out.
//

import SwiftUI

struct TournamentDaysView: View {
    @Bindable var viewModel: TournamentDaysViewModel
    let onMatch: (String) -> Void
    let onPlayer: (StagePlayer) -> Void
    let onDraw: (UIView?) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawSource = ZoomSource.Box()
    @Namespace private var strip

    var body: some View {
        GeometryReader { proxy in
            page(proxy.stageRoom(), bottom: proxy.safeAreaInsets.bottom)
                .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .background(Color(.systemBackground))
        .sensoryFeedback(.selection, trigger: viewModel.selectedDay) { old, _ in old != nil }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func page(_ room: StageRoom, bottom: CGFloat) -> some View {
        VStack(spacing: 0) {
            if viewModel.hasFailed {
                ContentUnavailableView {
                    Text(L10n.Common.genericError)
                } actions: {
                    Button(L10n.SeasonHub.retry) { viewModel.startFollowing() }.buttonStyle(.borderedProminent)
                }
            } else if !viewModel.hasLoaded {
                ProgressView().controlSize(.large).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if room.isWide, !viewModel.days.isEmpty {
                HStack(spacing: 0) {
                    // Whole points for the pager: fractions add up day by day until the next one shows.
                    sidebar.frame(width: room.size.width - (room.size.width - room.firstSide(316)).rounded(.down))
                    pager(room, bottom: bottom)
                }
            } else if room.isTable, !viewModel.days.isEmpty {
                // The players stand up; choosing the day and the draw lies below the fold.
                pager(room, bottom: 0).frame(height: room.stageHeight(0))
                Spacer(minLength: StageFold.margin)
                header(room, drawSide: 168)
                Spacer(minLength: 0)
                dayStrip.padding(.bottom, 16)
            } else {
                header(room, drawSide: room.pick(60, roomy: 104))
                if viewModel.days.isEmpty {
                    ContentUnavailableView { Text(L10n.TournamentDays.empty) }
                } else {
                    dayStrip
                    pager(room, bottom: bottom)
                }
            }
        }
    }

    // MARK: Beside the matches

    /// On a wide window the tournament stands beside its matches, and the draw is large enough to read.
    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            titles(size: 40)
                .padding(.horizontal, 12)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 5), spacing: 10) {
                ForEach(viewModel.days) { day in
                    DayBall(day: day, isSelected: day.id == viewModel.selectedDay, namespace: strip) { select(day.id) }
                }
            }
            .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.8), value: viewModel.selectedDay)
            .padding(.top, 24)
            Spacer(minLength: 20)
            if viewModel.showsDraw {
                drawButton(side: 236).frame(maxWidth: .infinity)
                Spacer(minLength: 16)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 12)
    }

    // MARK: Header

    private func titles(size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: viewModel.title)
                .font(.stage(size))
                .tracking(-0.02 * size)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 2) {
                if !viewModel.place.isEmpty { Text(verbatim: viewModel.place) }
                Text(verbatim: [viewModel.dates, countdown].compactMap { $0 }.joined(separator: " · "))
            }
            .font(size > 30 ? .body.weight(.medium) : .subheadline.weight(.medium))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
    }

    private func header(_ room: StageRoom, drawSide: CGFloat) -> some View {
        HStack(alignment: .top, spacing: 12) {
            titles(size: room.pick(30, roomy: 44))
                .frame(maxWidth: .infinity, alignment: .leading)
            if viewModel.showsDraw { drawButton(side: drawSide) }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private var countdown: String? {
        viewModel.daysToGo.map { "\($0) \($0 == 1 ? L10n.SeasonHub.dayToGo : L10n.SeasonHub.daysToGo)" }
    }

    private func drawButton(side: CGFloat) -> some View {
        Button { onDraw(drawSource.view) } label: {
            VStack(spacing: side > 60 ? 10 : 5) {
                Group {
                    if let draw = viewModel.draw {
                        MiniDraw(draw: draw).background { ZoomSource(box: drawSource) }
                    } else {
                        Image(systemName: "list.bullet.indent").font(.title2.weight(.semibold))
                    }
                }
                .frame(width: side, height: side)
                Text(L10n.TournamentDays.draw).font((side > 60 ? Font.callout : .footnote).weight(.bold))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.92))
        .accessibilityLabel(L10n.Tournament.viewBracket)
    }

    // MARK: Days

    private var dayStrip: some View {
        GeometryReader { proxy in
            let width = max(42, (proxy.size.width - 24) / CGFloat(viewModel.days.count))
            ScrollViewReader { reader in
                ScrollView(.horizontal) {
                    HStack(spacing: 0) {
                        ForEach(viewModel.days) { day in
                            DayBall(day: day, isSelected: day.id == viewModel.selectedDay, namespace: strip) { select(day.id) }
                                .id(day.id)
                                .frame(width: min(width, StageRoom(proxy.size).pick(72, roomy: 104)))
                        }
                    }
                    .padding(.horizontal, 12)
                    .frame(minWidth: proxy.size.width)
                    .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.8), value: viewModel.selectedDay)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                .onAppear {
                    if let day = viewModel.selectedDay { reader.scrollTo(day, anchor: .center) }
                }
                .onChange(of: viewModel.selectedDay) { _, day in
                    guard let day else { return }
                    withAnimation(reduceMotion ? nil : .default) { reader.scrollTo(day, anchor: .center) }
                }
            }
        }
        .frame(height: 72)
    }

    private func select(_ day: Date) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.9)) { viewModel.selectedDay = day }
    }

    /// Runs on under the bar at the bottom; what there is to read stays above it.
    private func pager(_ room: StageRoom, bottom: CGFloat) -> some View {
        GeometryReader { proxy in
            let clear = CGSize(width: proxy.size.width, height: proxy.size.height - bottom)
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(viewModel.days) { day in
                        DayPage(day: day, size: clear, bottom: bottom, isRoomy: room.isRoomy, onMatch: onMatch, onPlayer: onPlayer,
                                onUndecided: viewModel.showsDraw ? { onDraw(drawSource.view) } : nil,
                                onRefresh: { await viewModel.reload() })
                            .frame(width: proxy.size.width, height: proxy.size.height)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $viewModel.selectedDay)
            .scrollIndicators(.hidden)
            // A day waiting beside this one must not show under a bar at the side.
            .clipped()
        }
        .ignoresSafeArea(edges: bottom > 0 ? .bottom : [])
    }
}

// MARK: - Day strip

private struct DayBall: View {
    let day: MatchDay
    let isSelected: Bool
    let namespace: Namespace.ID
    let action: () -> Void

    private var number: String { String(Calendar.current.component(.day, from: day.id)) }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Text(verbatim: number)
                    .font(.stage(16))
                    .foregroundStyle(isSelected ? Color(.systemBackground) : .primary)
                    .frame(width: 40, height: 40)
                    .background {
                        ZStack {
                            if day.phase == .past {
                                Circle().fill(Color(.systemGray5))
                            } else {
                                Circle().strokeBorder(day.phase == .today ? Color.red : Color(.systemGray3), lineWidth: 2.5)
                            }
                            if isSelected {
                                Circle().fill(Color.primary).matchedGeometryEffect(id: "selection", in: namespace)
                            }
                        }
                    }
                Text(verbatim: AppDateFormatter.display("EEE").string(from: day.id))
                    .font(.footnote.weight(isSelected || day.phase == .today ? .bold : .medium))
                    .foregroundStyle(day.phase == .today ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(AppDateFormatter.display("EEEEdMMMM").string(from: day.id))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Rows of matches

/// Matches next to each other; one left over at the end takes the whole row.
struct DuelRows: View {
    let duels: [Duel]
    let width: CGFloat
    let height: CGFloat
    let columns: Int
    var isAlone = false
    /// How far the last row runs on below, under a bar.
    var bleed: CGFloat = 0
    /// What tapping a match does; nil when there is nothing behind it.
    let onOpen: (Duel) -> (() -> Void)?
    let onPlayer: (StagePlayer) -> Void

    private static let spacing: CGFloat = 3

    var body: some View {
        ForEach(rows, id: \.first?.id) { row in
            let card = (width - CGFloat(row.count - 1) * Self.spacing) / CGFloat(row.count)
            // The last row runs on through the space below it as well.
            let runsOn = bleed > 0 && row.last?.id == duels.last?.id
            HStack(spacing: Self.spacing) {
                ForEach(Array(row.enumerated()), id: \.element.id) { index, duel in
                    DuelCard(duel: duel, size: CGSize(width: card, height: height), originX: CGFloat(index) * (card + Self.spacing),
                             onOpen: onOpen(duel), onPlayer: onPlayer, isAlone: isAlone, bleed: runsOn ? bleed + Self.spacing : 0)
                }
            }
            .padding(.bottom, runsOn ? 0 : Self.spacing)
        }
    }

    private var rows: [[Duel]] {
        stride(from: 0, to: duels.count, by: columns).map { Array(duels[$0..<min(duels.count, $0 + columns)]) }
    }
}

// MARK: - One day

private struct DayPage: View {
    let day: MatchDay
    /// Clear of the bar at the bottom, which covers `bottom` more.
    let size: CGSize
    let bottom: CGFloat
    /// Of the whole window; on a half open screen a day has only one side of it.
    let isRoomy: Bool
    let onMatch: (String) -> Void
    let onPlayer: (StagePlayer) -> Void
    let onUndecided: (() -> Void)?
    let onRefresh: () async -> Void

    private static let headerHeight: CGFloat = 40
    private static let spacing: CGFloat = 3

    var body: some View {
        // A quiet day fills the page; a busy one scrolls.
        let isAlone = isRoomy && day.groups.reduce(0) { $0 + $1.duels.count } == 1
        let columns = columns, height = max(112, cardHeight(columns: columns))

        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(day.groups) { group in
                    HStack(alignment: .firstTextBaseline) {
                        Text(verbatim: RoundName.localized(group.id))
                            .font(.headline.weight(.heavy))
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        if let bestOf = group.bestOf {
                            Text(L10n.MatchDetail.bestOf(bestOf)).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 20)
                    .frame(height: Self.headerHeight)

                    DuelRows(duels: group.duels, width: size.width, height: height, columns: columns, isAlone: isAlone,
                             bleed: group.id == day.groups.last?.id ? bottom : 0,
                             onOpen: { $0.isUndecided ? onUndecided : { [id = $0.id] in onMatch(id) } }, onPlayer: onPlayer)
                }
            }
        }
        .contentMargins(.bottom, bottom, for: .scrollIndicators)
        .refreshable { await onRefresh() }
    }

    /// One or two matches in a row, whichever gives two players side by side the better shape.
    private var columns: Int {
        guard StageRoom(size).isRoomy, day.groups.contains(where: { $0.duels.count > 1 }) else { return 1 }
        func misfit(_ columns: Int) -> CGFloat {
            abs(log(size.width / CGFloat(columns) / max(112, cardHeight(columns: columns)) / 1.7))
        }
        return misfit(1) <= misfit(2) ? 1 : 2
    }

    private func cardHeight(columns: Int) -> CGFloat {
        let rows = day.groups.reduce(0) { $0 + ($1.duels.count + columns - 1) / columns }
        let free = size.height - CGFloat(day.groups.count) * Self.headerHeight - CGFloat(rows) * Self.spacing
        return (free / CGFloat(max(rows, 1))).rounded(.down)
    }
}

/// Gives way under the finger.
struct PressStyle: ButtonStyle {
    let scale: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? scale : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}
