//
//  HomeCoordinator.swift
//  Snooker
//
//  Created by Tayfun Susamcioglu on 1.12.2025.
//

import UIKit

final class HomeCoordinator: Coordinator {
    weak var navigationController: UINavigationController!
    weak var mainViewController: HomeViewController?
    var childCoordinators: [Coordinator] = []
    
    init(navigationController: UINavigationController!) {
        self.navigationController = navigationController
    }
    
    func start() {
        let viewController = HomeBuilder.make()
        viewController.coordinator = self
        mainViewController = viewController
        navigationController.setViewControllers([viewController], animated: true)
    }
    
    func showBracket(matches: [MatchDTO], title: String, from source: UIView? = nil) {
        if !InterfaceStyle.usesClassic, let ring = makeDrawRing(matches: matches, title: title) {
            ring.zoom(from: source)
            navigationController.pushViewController(ring, animated: true)
            return
        }
        showAllRounds(matches: matches, title: title)
    }

    private func showAllRounds(matches: [MatchDTO], title: String) {
        if !InterfaceStyle.usesClassic {
            navigationController.pushViewController(DrawRoundsController(
                matches: matches,
                title: title,
                onMatch: { [weak self] in self?.handle(route: .matchDetail(presentation: $0)) },
                onPlayer: { [weak self] in self?.handle(route: .playerDetail(presentation: $0)) }
            ), animated: true)
            return
        }
        let viewController = BracketViewController(matches: matches, title: title)
        navigationController.pushViewController(viewController, animated: true)
    }

    /// The new interface's bracket; nil for draws it can't show as a ring.
    private func makeDrawRing(matches: [MatchDTO], title: String) -> DrawViewController? {
        guard let ring = DrawViewController(matches: matches, title: title) else { return nil }
        ring.onPlayer = { [weak self] in self?.handle(route: .playerDetail(presentation: $0)) }
        ring.onMatch = { [weak self] in
            var match = $0
            match.tournamentName = match.tournamentName ?? title
            self?.handle(route: .matchDetail(presentation: match))
        }
        ring.onFullDraw = { [weak self] in self?.showAllRounds(matches: matches, title: title) }
        return ring
    }

    func handle(route: HomeRoute) {
        switch route {
        case .matchDetail(let presentation):
            let detail = presentation.matchDetailPresentation()
            if !InterfaceStyle.usesClassic {
                navigationController.pushViewController(MatchStoryController(
                    match: detail,
                    onHome: { [weak self] in self?.openPlayerDetail(presentation.homePlayerDetailPresentation()) },
                    onAway: { [weak self] in self?.openPlayerDetail(presentation.awayPlayerDetailPresentation()) },
                    onHeadToHead: { [weak self] in self?.presentHeadToHead(header: detail.headToHeadHeaderPresentation) }
                ), animated: true)
                return
            }
            let viewController = MatchDetailBuilder.make(presentation: detail)
            viewController.onHeadToHeadTapped = { [weak self] in
                self?.presentHeadToHead(header: detail.headToHeadHeaderPresentation)
            }
            viewController.onHomePlayerTapped = { [weak self] in
                self?.openPlayerDetail(presentation.homePlayerDetailPresentation())
            }
            viewController.onAwayPlayerTapped = { [weak self] in
                self?.openPlayerDetail(presentation.awayPlayerDetailPresentation())
            }
            navigationController.pushViewController(viewController, animated: true)

        case .playerDetail(let presentation):
            openPlayerDetail(presentation)
        }
    }

    private func openPlayerDetail(_ presentation: PlayerDetailPresentation) {
        let playerDetailCoordinator = PlayerDetailCoordinator(navigationController: navigationController)
        playerDetailCoordinator.parentCoordinator = self
        childCoordinators.append(playerDetailCoordinator)
        playerDetailCoordinator.start(with: presentation)
    }

    /// Opens the existing Head-to-Head sheet for the two players.
    private func presentHeadToHead(header: HeadToHeadHeaderPresentation) {
        let pvpCoordinator = HeadToHeadCoordinator(navigationController: navigationController)
        pvpCoordinator.parentCoordinator = self
        childCoordinators.append(pvpCoordinator)
        pvpCoordinator.start(with: header)
    }
}
