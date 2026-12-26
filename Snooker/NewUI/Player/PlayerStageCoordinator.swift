//
//  PlayerStageCoordinator.swift
//  Snooker
//

import SwiftUI
import UIKit

final class PlayerStageCoordinator {

    private weak var navigationController: UINavigationController?
    /// Match detail is reached the way Home always has.
    private let routes: HomeCoordinator

    init(navigationController: UINavigationController) {
        self.navigationController = navigationController
        routes = HomeCoordinator(navigationController: navigationController)
    }

    /// With more than one player the page can be swiped from one to the next;
    /// `onLeave` tells who was on screen last.
    func push(_ players: [PlayerDetailPresentation], at index: Int = 0, onLeave: ((String) -> Void)? = nil) {
        let model = PlayerStageModel(players: players, index: index)
        guard !model.pages.isEmpty else { return }
        navigationController?.pushViewController(PlayerStageController(model: model, coordinator: self, onLeave: onLeave), animated: true)
    }

    /// The player page as part of another screen; that screen says who is shown.
    func embedded(_ players: [PlayerDetailPresentation], at index: Int) -> PlayerStageController? {
        let model = PlayerStageModel(players: players, index: index)
        return model.pages.isEmpty ? nil : PlayerStageController(model: model, coordinator: self, onLeave: nil)
    }

    fileprivate func openMatch(_ match: PlayerMatchDTO) {
        routes.handle(route: .matchDetail(presentation: HomeCellPresentation(match: MatchDTO(meeting: match))))
    }
}

/// Holds its coordinator, so a pushed page needs no other owner.
final class PlayerStageController: UIHostingController<PlayerStageView> {

    private let model: PlayerStageModel
    private let coordinator: PlayerStageCoordinator
    private let onLeave: ((String) -> Void)?

    init(model: PlayerStageModel, coordinator: PlayerStageCoordinator, onLeave: ((String) -> Void)?) {
        self.model = model
        self.coordinator = coordinator
        self.onLeave = onLeave
        super.init(rootView: PlayerStageView(model: model) { [weak coordinator] in coordinator?.openMatch($0) })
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
        // Beside a list the bar belongs to the list.
        if !isEmbedded { navigationController?.setNavigationBarHidden(false, animated: animated) }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if let id = model.currentID { onLeave?(id) }
    }

    // MARK: Beside a list

    private var isEmbedded: Bool { !(parent is UINavigationController) }

    /// Shows another player. Neighbours roll in; anyone further away is simply there.
    func show(playerID: String) {
        guard playerID != model.currentID,
              let target = model.pages.firstIndex(where: { $0.id == playerID }) else { return }
        let current = model.pages.firstIndex { $0.id == model.currentID } ?? target
        let isNear = abs(target - current) == 1 && !UIAccessibility.isReduceMotionEnabled
        withAnimation(isNear ? .spring(response: 0.5, dampingFraction: 0.86) : nil) { model.currentID = playerID }
    }

    /// Tells whenever a swipe on the page brings on somebody else.
    func onChange(_ action: @escaping @MainActor @Sendable (String) -> Void) {
        withObservationTracking { _ = model.currentID } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                if let id = self.model.currentID { action(id) }
                self.onChange(action)
            }
        }
    }
}

extension MatchDTO {
    /// A match as the per-player lists have it.
    init(meeting: PlayerMatchDTO) {
        let unknown = PlayerDTO(firstName: nil, surname: nil, country: nil, countryCode: nil, dob: nil, turnedPro: nil, photoUrl: nil, rank: nil)
        self.init(
            id: meeting.matchId, round: meeting.round, status: meeting.status, numberOfFrames: nil, startDateTime: meeting.startDateTime,
            homePlayerId: meeting.homePlayerId, awayPlayerId: meeting.awayPlayerId,
            homePlayerScore: meeting.homePlayerScore, awayPlayerScore: meeting.awayPlayerScore,
            homePlayer: meeting.homePlayer, awayPlayer: meeting.awayPlayer ?? unknown, frames: nil, tournamentName: meeting.tournamentName
        )
    }
}
