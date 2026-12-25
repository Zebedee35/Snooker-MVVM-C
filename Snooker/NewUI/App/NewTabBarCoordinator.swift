//
//  NewTabBarCoordinator.swift
//  Snooker
//
//  Tab bar of the new interface. Screens are replaced one at a time: a tab
//  that has not been redesigned yet runs the classic coordinator, so the app
//  stays complete at every step.
//
//  Redesigned so far: Season, Live, Home (the tournament day by day),
//  the tournament bracket (Draw), match detail (Story),
//  Ranking and the player page (Player).
//

import UIKit

final class NewTabBarCoordinator: TabShellCoordinator {

    private let navigationController: UINavigationController
    private var tabs: [Coordinator] = []
    private var tabBarController: UITabBarController?

    var initialTabIndex = 2
    var selectedTabIndex: Int { tabBarController?.selectedIndex ?? initialTabIndex }

    init(navigationController: UINavigationController) {
        self.navigationController = navigationController
    }

    func start() {
        let controller = UITabBarController()
        controller.tabBar.tintColor = .label

        controller.viewControllers = [
            makeTab(L10n.Tab.season, icon: "circle.grid.2x2.fill") { SeasonHubCoordinator(navigationController: $0) },
            makeTab(L10n.Tab.live, icon: "dot.radiowaves.left.and.right") { LiveStageCoordinator(navigationController: $0) },
            makeTab(L10n.Tab.home, icon: "trophy.fill") { TournamentDaysCoordinator(navigationController: $0) },
            makeTab(L10n.Tab.ranking, icon: "chart.bar.fill") { RankingStageCoordinator(navigationController: $0) },
            makeTab(L10n.Tab.settings, icon: "gearshape.fill") { SettingsCoordinator(navigationController: $0) }
        ]
        controller.selectedIndex = initialTabIndex
        tabBarController = controller

        navigationController.setViewControllers([controller], animated: false)
    }

    private func makeTab(
        _ title: String,
        icon: String,
        coordinator makeCoordinator: (UINavigationController) -> Coordinator
    ) -> UINavigationController {
        let tabNavigation = UINavigationController()
        let coordinator = makeCoordinator(tabNavigation)
        coordinator.start()
        tabs.append(coordinator)
        tabNavigation.tabBarItem = UITabBarItem(title: title, image: UIImage(systemName: icon), tag: tabs.count - 1)
        return tabNavigation
    }
}
