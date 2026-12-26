//
//  SeasonHubView.swift
//  Snooker
//

import SwiftUI

struct SeasonHubView: View {
    @Bindable var viewModel: SeasonHubViewModel
    let onOpenEvent: (String) -> Void
    let onOpenAll: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let room = proxy.stageRoom()
            let panel = room.isWide
                ? CGSize(width: room.firstSide(proxy.size.width * 0.42), height: proxy.size.height)
                : CGSize(width: proxy.size.width, height: room.stageHeight(min(max(proxy.size.height * 0.40, 270), room.pick(350, roomy: 480))))
            // A bar at the side leaves no edge for the ball to roll over.
            let isBarred = !room.isWide && proxy.safeAreaInsets.trailing > 0
            // One layout type for both, so turning an iPad moves the same views.
            let layout = room.isWide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
            layout {
                hero(panel, room: room, isBarred: isBarred)
                    .frame(width: panel.width, height: panel.height)
                    .background(viewModel.selectedStyle.color.ignoresSafeArea(edges: room.isWide ? [.top, .leading, .bottom] : [.top, .horizontal]))
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: viewModel.selectedID)
                rack(room)
                    .padding(.top, room.isTable ? StageFold.margin : 0)
            }
        }
        .background(Color(.systemBackground))
        .sensoryFeedback(.selection, trigger: viewModel.selectedID) { old, _ in old != nil }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    // MARK: Header

    private func hero(_ panel: CGSize, room: StageRoom, isBarred: Bool) -> some View {
        let ink = viewModel.selectedStyle.ink
        // Stacked, the ball ends above the button in the corner below it.
        let ball = room.isWide ? min(panel.width * 0.78, panel.height * 0.5) : room.pick(isBarred ? 160 : 184, roomy: min(300, panel.height * 0.66, panel.height - 136))
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                seasonMenu
                Spacer()
                Text(viewModel.selected?.dates ?? "")
                    .font(.callout.weight(.semibold))
            }
            .padding(.top, 8)

            if let event = viewModel.selected {
                SeasonHeroDetails(
                    event: event,
                    isNext: event.id == viewModel.focusID,
                    position: viewModel.position(of: event),
                    total: viewModel.events.count,
                    titles: event.final.map { viewModel.titles(of: $0.champion) } ?? 0,
                    style: viewModel.selectedStyle,
                    isRoomy: room.isRoomy,
                    // Beside the ball, or above it.
                    titleWidth: room.isWide ? panel.width - 48 : room.pick(188, roomy: panel.width - ball - 24),
                    onOpen: { onOpenEvent(event.id) }
                )
            } else {
                Spacer()
            }
        }
        .padding(.horizontal, room.pick(20, roomy: 24))
        .padding(.bottom, room.pick(18, roomy: 24))
        .foregroundStyle(ink)
        .background(alignment: room.isWide ? .trailing : .topTrailing) {
            heroBall(ball, isWhole: isBarred).offset(x: isBarred ? -14 : ball * 0.163, y: room.isWide ? 20 : room.pick(40, roomy: 56))
        }
        .clipped()
    }

    private var seasonMenu: some View {
        Menu {
            ForEach(viewModel.seasons) { season in
                Button {
                    viewModel.select(season: season)
                } label: {
                    if season == viewModel.season {
                        Label(season.name, systemImage: "checkmark")
                    } else {
                        Text(verbatim: season.name)
                    }
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(L10n.SeasonHub.title(viewModel.season?.name ?? ""))
                    .font(.title3.weight(.bold))
                Image(systemName: "chevron.down").font(.footnote.weight(.bold))
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .disabled(viewModel.seasons.isEmpty)
    }

    /// Rolls in from the right whenever another event is chosen.
    @ViewBuilder private func heroBall(_ side: CGFloat, isWhole: Bool) -> some View {
        if let event = viewModel.selected {
            Group {
                if let champion = event.final?.champion {
                    PlayerBall(player: champion)
                } else {
                    Circle().fill(.white).overlay {
                        if event.phase == .upcoming {
                            VStack(spacing: 2) {
                                Text(verbatim: "\(event.daysToGo)").font(.stage(side * 0.315, weight: .black))
                                Text(event.daysToGo == 1 ? L10n.SeasonHub.dayToGo : L10n.SeasonHub.daysToGo)
                                    .font(side > 200 ? .title2.weight(.bold) : .callout.weight(.bold))
                            }
                            .padding(.trailing, isWhole ? 0 : side * 0.13)
                            .minimumScaleFactor(0.6)
                            .foregroundStyle(Color(.sRGB, red: 0.06, green: 0.07, blue: 0.09))
                        }
                    }
                }
            }
            .frame(width: side, height: side)
            .id("\(event.id)-\(event.final != nil)")
            .transition(reduceMotion ? .opacity : .asymmetric(insertion: .modifier(
                active: RollIn(progress: 0, side: side), identity: RollIn(progress: 1, side: side)
            ), removal: .opacity))
            .allowsHitTesting(false)
        }
    }

    // MARK: Rack

    @ViewBuilder private func rack(_ room: StageRoom) -> some View {
        if viewModel.hasFailed {
            ContentUnavailableView {
                Text(L10n.Common.genericError)
            } actions: {
                Button(L10n.SeasonHub.retry) { viewModel.load() }.buttonStyle(.borderedProminent)
            }
        } else if viewModel.events.isEmpty {
            ProgressView().controlSize(.large).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            GeometryReader { proxy in
                let columns = 5
                let rows = (viewModel.events.count + columns - 1) / columns
                let available = proxy.size.height - 56
                let rowHeight = min(max(available / CGFloat(max(rows, 1)), 92), room.pick(104, roomy: 190))
                // Larger balls where there is room for them, but never touching.
                let ball = room.isRoomy ? min(120, max(54, min(rowHeight - 56, (proxy.size.width - 24) / CGFloat(columns) - 28))) : 54
                let fits = rowHeight * CGFloat(rows) <= available

                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: columns), spacing: 0) {
                        ForEach(viewModel.events) { event in
                            SeasonBallCell(
                                event: event,
                                isSelected: event.id == viewModel.selectedID,
                                emphasis: emphasis(for: event),
                                side: ball
                            ) { select(event.id) }
                            .frame(height: rowHeight)
                        }
                    }
                    // Sliding a finger across the rack scrubs the season. Only
                    // when nothing scrolls, so the two never compete.
                    .gesture(scrub(width: proxy.size.width - 24, rowHeight: rowHeight, columns: columns),
                             including: fits ? .all : .subviews)
                    .padding(.horizontal, 12)
                    .padding(.top, 6)

                    Button(action: onOpenAll) {
                        HStack(spacing: 6) {
                            Text(L10n.SeasonHub.allEvents)
                            Image(systemName: "chevron.right").font(.caption.weight(.bold))
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
    }

    private func scrub(width: CGFloat, rowHeight: CGFloat, columns: Int) -> some Gesture {
        DragGesture(minimumDistance: 8).onChanged { value in
            let column = Int(value.location.x / (width / CGFloat(columns)))
            let row = Int(value.location.y / rowHeight)
            let index = row * columns + column
            guard value.location.x >= 0, value.location.y >= 0, column < columns,
                  viewModel.events.indices.contains(index) else { return }
            select(viewModel.events[index].id)
        }
    }

    private func select(_ id: String) {
        guard id != viewModel.selectedID else { return }
        withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.78)) {
            viewModel.selectedID = id
        }
    }

    /// Choosing a champion lights up everything else they won this season.
    private func emphasis(for event: SeasonEvent) -> SeasonBallCell.Emphasis {
        guard let champion = viewModel.selected?.final?.champion, let winner = event.final?.champion else { return .normal }
        return winner.id == champion.id ? .sameChampion : .dimmed
    }
}

// MARK: - Header details

private struct SeasonHeroDetails: View {
    let event: SeasonEvent
    let isNext: Bool
    let position: Int
    let total: Int
    let titles: Int
    let style: PlayerStyle
    let isRoomy: Bool
    let titleWidth: CGFloat
    let onOpen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: event.name)
                .font(.stage(isRoomy ? 50 : 30))
                .tracking(isRoomy ? -1 : -0.6)
                .lineLimit(3)
                .minimumScaleFactor(0.6)
                .frame(width: titleWidth, alignment: .leading)
                .padding(.top, 10)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: event.city)
                .font(isRoomy ? .title3.weight(.semibold) : .callout.weight(.semibold))
                .frame(width: titleWidth - 12, alignment: .leading)
                .padding(.top, 6)

            Spacer(minLength: 8)

            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(headline).font(isRoomy ? .largeTitle.weight(.heavy) : .title2.weight(.heavy)).lineLimit(1).minimumScaleFactor(0.6)
                    Text(detail).font(isRoomy ? .title3.weight(.medium) : .callout.weight(.medium)).lineLimit(2).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
                Button(action: onOpen) {
                    Text(L10n.SeasonHub.matches)
                        .font(.callout.weight(.bold))
                        .foregroundStyle(style.color)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 44)
                        .background(style.ink, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var headline: String {
        if let final = event.final { return final.champion.fullName }
        switch event.phase {
        case .playing: return L10n.SeasonHub.playing
        case .finished: return L10n.SeasonHub.finished
        case .upcoming: return isNext ? L10n.SeasonHub.next : L10n.SeasonHub.upcoming
        }
    }

    private var detail: String {
        guard let final = event.final else { return L10n.SeasonHub.position(position, of: total) }
        let result = L10n.SeasonHub.finalResult(
            opponent: final.runnerUp.familyName,
            score: "\(final.championScore)\u{2060}–\u{2060}\(final.runnerUpScore)"
        )
        return titles > 1 ? "\(result)\n\(L10n.SeasonHub.titles(titles))" : result
    }
}

// MARK: - Ball

private struct SeasonBallCell: View {
    enum Emphasis { case normal, sameChampion, dimmed }

    let event: SeasonEvent
    let isSelected: Bool
    let emphasis: Emphasis
    let side: CGFloat
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    private var ring: Color {
        if let champion = event.final?.champion { return champion.style.outline(on: colorScheme) }
        if event.phase == .finished { return Color(.systemGray3) }
        return colorScheme == .dark ? Color(.sRGB, red: 0.33, green: 0.74, blue: 0.5) : PlayerStyle.table.color
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                ball
                    .frame(width: side, height: side)
                    .compositingGroup()
                    .opacity(emphasis == .dimmed ? 0.35 : 1)
                    .padding(4)
                    .overlay {
                        Circle().strokeBorder(ring, lineWidth: 3)
                            .opacity(isSelected ? 1 : emphasis == .sameChampion ? 0.7 : 0)
                    }
                    .scaleEffect(isSelected ? 1.06 : 1)
                Text(verbatim: event.shortName)
                    .font((side > 54 ? Font.callout : .footnote).weight(isSelected ? .bold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .padding(.horizontal, 2)
                    .foregroundStyle(.primary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: [event.name, event.dates, event.final?.champion.fullName].compactMap { $0 }.joined(separator: ", ")))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder private var ball: some View {
        if let champion = event.final?.champion {
            PlayerBall(player: champion)
        } else {
            Circle()
                .strokeBorder(ring, lineWidth: 2.5)
                .overlay {
                    Text(verbatim: event.startDay)
                        .font(.stage(side * 0.315))
                        .foregroundStyle(.primary)
                }
        }
    }
}

/// A ball rolling to rest: it turns exactly as far as it travels.
private struct RollIn: ViewModifier, Animatable {
    var progress: CGFloat
    let side: CGFloat
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let distance = (1 - progress) * side * 1.3
        content
            .rotationEffect(.radians(distance * 2 / side))
            .offset(x: distance)
    }
}
