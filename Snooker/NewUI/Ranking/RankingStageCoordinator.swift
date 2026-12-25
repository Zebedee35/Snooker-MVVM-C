//
//  RankingStageCoordinator.swift
//  Snooker
//

import UIKit

final class RankingStageCoordinator: Coordinator {

    private weak var navigationController: UINavigationController?

    init(navigationController: UINavigationController) {
        self.navigationController = navigationController
    }

    func start() {
        let page = RankingStageViewController()
        page.onPlayer = { [weak self, weak page] players, index in
            guard let navigationController = self?.navigationController else { return }
            PlayerStageCoordinator(navigationController: navigationController)
                .push(players, at: index) { page?.focus(playerID: $0) }
        }
        navigationController?.setViewControllers([page], animated: false)
    }
}
