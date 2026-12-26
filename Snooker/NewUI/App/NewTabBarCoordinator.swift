//
//  NewTabBarCoordinator.swift
//  Snooker
//
//  Tab bar of the new interface. The pages behind Settings (profile,
//  language, tips, announcements) are shared with the classic one.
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
        let controller = StageTabBarController()
        controller.tabBar.tintColor = .label

        controller.viewControllers = [
            makeTab(L10n.Tab.season, icon: "circle.grid.2x2.fill") { SeasonHubCoordinator(navigationController: $0) },
            makeTab(L10n.Tab.live, icon: "dot.radiowaves.left.and.right") { LiveStageCoordinator(navigationController: $0) },
            makeTab(L10n.Tab.home, icon: "trophy.fill") { TournamentDaysCoordinator(navigationController: $0) },
            makeTab(L10n.Tab.ranking, icon: "chart.bar.fill") { RankingStageCoordinator(navigationController: $0) },
            makeTab(L10n.Tab.settings, icon: "gearshape.fill") { SettingsStageCoordinator(navigationController: $0) }
        ]
        controller.selectedIndex = initialTabIndex
        if UIDevice.current.userInterfaceIdiom == .pad {
            // The bar at the top of an iPad takes its colour from the view, not from the tab bar.
            controller.view.tintColor = .label
            controller.viewControllers?.forEach { $0.view.tintColor = UIColor(named: "AccentColor") ?? .systemBlue }
        }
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

/// The pages have their own titles and no navigation bar, so in a narrow iPad
/// window nothing keeps those titles clear of the window's own buttons.
private final class StageTabBarController: UITabBarController {

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard #available(iOS 26.0, *), traitCollection.userInterfaceIdiom == .pad else { return }
        // In a wide window the tab bar is at the top and the titles are below it.
        let isNarrow = traitCollection.horizontalSizeClass == .compact
        let clear = view.edgeInsets(for: .safeArea(cornerAdaptation: .vertical)).top - view.safeAreaInsets.top
        for tab in viewControllers ?? [] {
            guard let page = (tab as? UINavigationController)?.viewControllers.first else { continue }
            let top = isNarrow ? max(0, clear) : 0
            if page.additionalSafeAreaInsets.top != top { page.additionalSafeAreaInsets.top = top }
        }
    }
}

extension UIViewController {
    /// On iPad the bar leaves out the right-hand buttons of the first page that
    /// brings any, after a page without a bar. Only showing the bar anew draws
    /// them; both steps fall in one frame, so nothing flickers.
    func redrawBarButtonsOnPad() {
        guard traitCollection.userInterfaceIdiom == .pad, navigationItem.rightBarButtonItems?.isEmpty == false else { return }
        navigationController?.setNavigationBarHidden(true, animated: false)
        navigationController?.setNavigationBarHidden(false, animated: false)
    }
}
