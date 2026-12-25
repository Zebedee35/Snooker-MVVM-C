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

    fileprivate func openMatch(_ match: PlayerMatchDTO) {
        let unknown = PlayerDTO(firstName: nil, surname: nil, country: nil, countryCode: nil, dob: nil, turnedPro: nil, photoUrl: nil, rank: nil)
        routes.handle(route: .matchDetail(presentation: HomeCellPresentation(match: MatchDTO(
            id: match.matchId, round: match.round, status: match.status, numberOfFrames: nil, startDateTime: match.startDateTime,
            homePlayerId: match.homePlayerId, awayPlayerId: match.awayPlayerId,
            homePlayerScore: match.homePlayerScore, awayPlayerScore: match.awayPlayerScore,
            homePlayer: match.homePlayer, awayPlayer: match.awayPlayer ?? unknown, frames: nil, tournamentName: match.tournamentName
        ))))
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
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if let id = model.currentID { onLeave?(id) }
    }
}
