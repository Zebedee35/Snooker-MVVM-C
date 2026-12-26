//
//  SeasonEventsView.swift
//  Snooker
//
//  The whole season month by month, qualifying weeks and leagues included.
//

import Observation
import SwiftUI
import UIKit

@Observable
final class SeasonEventsModel {

    struct Month: Identifiable {
        let id: Date
        let name: String
        var events: [SeasonEvent]
    }

    private(set) var months: [Month] = []
    private(set) var seasons: [SeasonsDTO] = []
    private(set) var season: SeasonsDTO?
    private(set) var hasLoaded = false
    private(set) var hasFailed = false
    /// On now, or up next.
    private(set) var focusID: String?

    @ObservationIgnored private let service: SeasonListServiceProtocol
    @ObservationIgnored private var titled: Set<String> = []
    @ObservationIgnored private var loading: Task<Void, Never>?

    init(season: SeasonsDTO?, service: SeasonListServiceProtocol = SeasonListService()) {
        self.season = season
        self.service = service
        load()
    }

    func select(_ season: SeasonsDTO) {
        guard season != self.season else { return }
        self.season = season
        load()
    }

    func load() {
        loading?.cancel()
        hasLoaded = false
        hasFailed = false
        loading = Task {
            do {
                if seasons.isEmpty { seasons = try await service.fetchAvailableSeasons() }
                guard let target = season ?? seasons.first(where: \.current) ?? seasons.first else { throw URLError(.resourceUnavailable) }
                let tournaments = try await service.fetchTournaments(for: target.id)
                try Task.checkCancellation()
                season = target
                show(tournaments)
                hasLoaded = true
            } catch {
                if !Task.isCancelled { hasFailed = true }
            }
        }
    }

    private func show(_ tournaments: [TournamentDTO]) {
        titled = Set(tournaments.filter { SeasonHubViewModel.isMainEvent($0.name) }.map(\.id))
        let events = tournaments.compactMap(SeasonHubViewModel.makeEvent).sorted { $0.period.lowerBound < $1.period.lowerBound }
        focusID = (events.first { $0.phase == .playing } ?? events.first { $0.phase == .upcoming })?.id
        let calendar = Calendar.current, formatter = AppDateFormatter.display("MMMMy")
        months = Dictionary(grouping: events) { calendar.dateInterval(of: .month, for: $0.period.lowerBound)?.start ?? $0.period.lowerBound }
            .sorted { $0.key < $1.key }
            .map { Month(id: $0.key, name: formatter.string(from: $0.key), events: $0.value) }
    }

    /// Asked for by a row as it comes on screen.
    func loadFinal(of event: SeasonEvent) async {
        guard event.phase != .upcoming, event.final == nil, titled.contains(event.id),
              let final = await SeasonFinalStore.fetch(tournamentID: event.id) else { return }
        for month in months.indices {
            if let index = months[month].events.firstIndex(where: { $0.id == event.id }) { months[month].events[index].final = final }
        }
    }
}

struct SeasonEventsView: View {
    let model: SeasonEventsModel
    let onOpen: (String) -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { proxy in
            let room = proxy.stageRoom()
            if model.hasFailed {
                ContentUnavailableView {
                    Text(L10n.Common.genericError)
                } actions: {
                    Button(L10n.SeasonHub.retry) { model.load() }.buttonStyle(.borderedProminent)
                }
            } else if !model.hasLoaded {
                ProgressView().controlSize(.large).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                list(room)
            }
        }
        .background(Color(.systemBackground))
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func list(_ room: StageRoom) -> some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    seasonMenu(room)
                    ForEach(model.months) { month in
                        Text(verbatim: month.name)
                            .font(.stage(room.pick(19, roomy: 24)))
                            .tracking(-0.3)
                            .accessibilityAddTraits(.isHeader)
                            .padding(.top, 30)
                            .padding(.bottom, 8)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 40), count: room.isRoomy ? 2 : 1), spacing: 0) {
                            ForEach(month.events) { event in
                                Button { onOpen(event.id) } label: { row(event, side: room.pick(50, roomy: 60)) }
                                    .buttonStyle(PressStyle(scale: 0.98))
                                    .id(event.id)
                                    .task { await model.loadFinal(of: event) }
                            }
                        }
                    }
                }
                .frame(maxWidth: 1040)
                .padding(.horizontal, room.pick(20, roomy: 32))
                .padding(.bottom, 32)
                .padding(.leading, room.columnsInset)
                .frame(maxWidth: .infinity)
            }
            .onAppear { reader.scrollTo(model.focusID, anchor: .center) }
        }
        .id(model.season?.id)
    }

    private func seasonMenu(_ room: StageRoom) -> some View {
        Menu {
            ForEach(model.seasons) { season in
                Button { model.select(season) } label: {
                    if season == model.season { Label(season.name, systemImage: "checkmark") } else { Text(verbatim: season.name) }
                }
            }
        } label: {
            HStack(spacing: 8) {
                Text(L10n.SeasonHub.title(model.season?.name ?? ""))
                    .font(.stage(room.pick(30, roomy: 44)))
                    .tracking(-0.6)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Image(systemName: "chevron.down").font(.body.weight(.bold))
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .foregroundStyle(.primary)
        .padding(.top, 4)
    }

    private func row(_ event: SeasonEvent, side: CGFloat) -> some View {
        HStack(spacing: 14) {
            ball(event, side: side).frame(width: side, height: side)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: event.name).font((side > 50 ? Font.title3 : .body).weight(.semibold)).lineLimit(2)
                Text(verbatim: [event.dates, event.city].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            .minimumScaleFactor(0.8)
            Spacer(minLength: 6)
            if let final = event.final {
                Text(verbatim: final.champion.familyName).font(.subheadline.weight(.bold)).lineLimit(1).fixedSize()
            } else if event.phase == .playing {
                Text(L10n.SeasonHub.playing).font(.subheadline.weight(.bold)).foregroundStyle(green).fixedSize()
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var green: Color { colorScheme == .dark ? Color(.sRGB, red: 0.33, green: 0.74, blue: 0.5) : PlayerStyle.table.color }

    @ViewBuilder private func ball(_ event: SeasonEvent, side: CGFloat) -> some View {
        if let champion = event.final?.champion {
            PlayerBall(player: champion)
        } else {
            Circle().strokeBorder(event.phase == .finished ? Color(.systemGray3) : green, lineWidth: 2.5)
                .overlay { Text(verbatim: event.startDay).font(.stage(side * 0.32)) }
        }
    }
}

final class SeasonEventsController: UIHostingController<SeasonEventsView> {

    init(season: SeasonsDTO?, onOpen: @escaping (String) -> Void) {
        super.init(rootView: SeasonEventsView(model: SeasonEventsModel(season: season), onOpen: onOpen))
        navigationItem.largeTitleDisplayMode = .never
        let clear = UINavigationBarAppearance()
        clear.configureWithTransparentBackground()
        navigationItem.scrollEdgeAppearance = clear
    }

    @MainActor required dynamic init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }
}
