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
        VStack(spacing: 0) {
            if viewModel.hasFailed {
                ContentUnavailableView {
                    Text(L10n.Common.genericError)
                } actions: {
                    Button(L10n.SeasonHub.retry) { viewModel.startFollowing() }.buttonStyle(.borderedProminent)
                }
            } else if !viewModel.hasLoaded {
                ProgressView().controlSize(.large).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                header
                if viewModel.days.isEmpty {
                    ContentUnavailableView { Text(L10n.TournamentDays.empty) }
                } else {
                    dayStrip
                    pager
                }
            }
        }
        .background(Color(.systemBackground))
        .sensoryFeedback(.selection, trigger: viewModel.selectedDay) { old, _ in old != nil }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: viewModel.title)
                    .font(.stage(30))
                    .tracking(-0.6)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: 2) {
                    if !viewModel.place.isEmpty { Text(verbatim: viewModel.place) }
                    Text(verbatim: [viewModel.dates, countdown].compactMap { $0 }.joined(separator: " · "))
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if viewModel.showsDraw { drawButton }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private var countdown: String? {
        viewModel.daysToGo.map { "\($0) \($0 == 1 ? L10n.SeasonHub.dayToGo : L10n.SeasonHub.daysToGo)" }
    }

    private var drawButton: some View {
        Button { onDraw(drawSource.view) } label: {
            VStack(spacing: 5) {
                Group {
                    if let draw = viewModel.draw {
                        MiniDraw(draw: draw).background { ZoomSource(box: drawSource) }
                    } else {
                        Image(systemName: "list.bullet.indent").font(.title2.weight(.semibold))
                    }
                }
                .frame(width: 60, height: 60)
                Text(L10n.TournamentDays.draw).font(.footnote.weight(.bold))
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
                                .frame(width: min(width, 72))
                        }
                    }
                    .padding(.horizontal, 12)
                    .frame(minWidth: proxy.size.width)
                    .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.8), value: viewModel.selectedDay)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                .onAppear { reader.scrollTo(viewModel.selectedDay, anchor: .center) }
                .onChange(of: viewModel.selectedDay) { _, day in
                    withAnimation(reduceMotion ? nil : .default) { reader.scrollTo(day, anchor: .center) }
                }
            }
        }
        .frame(height: 72)
    }

    private func select(_ day: Date) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.9)) { viewModel.selectedDay = day }
    }

    private var pager: some View {
        GeometryReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(viewModel.days) { day in
                        DayPage(day: day, size: proxy.size, onMatch: onMatch, onPlayer: onPlayer,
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
        }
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

// MARK: - One day

private struct DayPage: View {
    let day: MatchDay
    let size: CGSize
    let onMatch: (String) -> Void
    let onPlayer: (StagePlayer) -> Void
    let onUndecided: (() -> Void)?
    let onRefresh: () async -> Void

    private static let headerHeight: CGFloat = 40
    private static let spacing: CGFloat = 3

    var body: some View {
        // A quiet day fills the page; a busy one scrolls.
        let columns = size.width >= 700 && day.duels.count > 1 ? 2 : 1
        let rows = day.groups.reduce(0) { $0 + ($1.duels.count + columns - 1) / columns }
        let free = size.height - CGFloat(day.groups.count) * Self.headerHeight - CGFloat(rows) * Self.spacing
        let height = max(112, (free / CGFloat(max(rows, 1))).rounded(.down))
        let width = (size.width - CGFloat(columns - 1) * Self.spacing) / CGFloat(columns)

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

                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(width), spacing: Self.spacing), count: columns), spacing: Self.spacing) {
                        ForEach(Array(group.duels.enumerated()), id: \.element.id) { index, duel in
                            DuelCard(
                                duel: duel, size: CGSize(width: width, height: height),
                                originX: CGFloat(index % columns) * (width + Self.spacing),
                                onOpen: duel.isUndecided ? onUndecided : { onMatch(duel.id) },
                                onPlayer: onPlayer
                            )
                        }
                    }
                    .padding(.bottom, Self.spacing)
                }
            }
        }
        .refreshable { await onRefresh() }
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
