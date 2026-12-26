//
//  AppCoordinator.swift
//  Snooker
//
//  Created by Tayfun Susamcioglu on 5.10.2025.
//

import UIKit

final class AppCoordinator: Coordinator {
  
  enum AppChildCoordinators {
    case tabBar
  }
  
  let window: UIWindow
  private var childCoordinators: [AppChildCoordinators: Coordinator] = [:]
  /// Shows a match opened from a widget; kept because its screens call back into it.
  private var linkCoordinator: LiveScoreCoordinator?
  private var linkLoad: Task<Void, Never>?
  let navigationController: UINavigationController
  
  init(window: UIWindow) {
    self.window = window
    self.navigationController = UINavigationController()
    navigationController.isNavigationBarHidden = true // tabbar kullanacagim icin gizledim.
    self.window.rootViewController = navigationController
    self.window.makeKeyAndVisible()
    
    // Dark Mode ayarını uygula
    applyInitialDarkMode()

    // Screens read their strings once, when they are built, so a language
    // change is handled by rebuilding the UI from the root rather than by
    // having every view controller observe and re-apply its own labels.
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleLanguageChanged),
      name: .appLanguageChanged,
      object: nil
    )
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleInterfaceStyleChanged),
      name: .interfaceStyleChanged,
      object: nil
    )
  }

  deinit {
    NotificationCenter.default.removeObserver(self)
  }

  func start() {
    startTabBar()
    AnnouncementManager.shared.start(in: window)
  }

  private func startTabBar(selectedTabIndex: Int = 2) {
    let mainTabBarCoordinator: TabShellCoordinator = InterfaceStyle.usesClassic
      ? MainTabBarCoordinator(navigationController: navigationController)
      : NewTabBarCoordinator(navigationController: navigationController)
    mainTabBarCoordinator.initialTabIndex = selectedTabIndex
    childCoordinators[.tabBar] = mainTabBarCoordinator
    mainTabBarCoordinator.start()
  }

  /// Opens a match from a widget or a Live Activity, on Live while it is being
  /// played and on Home otherwise. Without a connection the app just opens.
  func openMatch(_ id: String) {
    linkLoad?.cancel()
    linkLoad = Task {
      var match = try? await SupabaseAPI.fetchLiveMatches().first { $0.id == id }
      let isLive = match != nil
      var tournamentName: String?
      if match == nil, let tournament = try? await SupabaseAPI.fetchTournamentWithMatches() {
        match = tournament.matches.first { $0.id == id }
        tournamentName = tournament.name
      }
      guard let match, !Task.isCancelled,
            let tabs = navigationController.viewControllers.first as? UITabBarController else { return }
      tabs.dismiss(animated: false)
      tabs.selectedIndex = isLive ? 1 : 2
      guard let tab = tabs.selectedViewController as? UINavigationController else { return }
      tab.popToRootViewController(animated: false)
      var presentation = LiveScoreCellPresentation(match: match)
      presentation.tournamentName = presentation.tournamentName ?? tournamentName
      let coordinator = LiveScoreCoordinator(navigationController: tab)
      linkCoordinator = coordinator
      coordinator.handle(route: .matchDetail(presentation: presentation))
    }
  }

  /// Rebuilds the tab bar in the new language, landing the user back on the
  /// tab they were using. Any screen they had pushed is lost — an acceptable
  /// trade for not threading a language observer through every controller,
  /// since the change is always made from Settings.
  @objc private func handleLanguageChanged() {
    rebuildTabBar()
  }

  /// Swaps the classic and new interfaces in place, a beat later so the
  /// switch the user just flipped is seen to finish moving.
  @objc private func handleInterfaceStyleChanged() {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
      SceneDelegate.configureNavigationBarAppearance()
      self?.rebuildTabBar()
    }
  }

  private func rebuildTabBar() {
    let previousTab = (childCoordinators[.tabBar] as? TabShellCoordinator)?.selectedTabIndex ?? 2

    UIView.transition(with: window, duration: 0.25, options: .transitionCrossDissolve) { [weak self] in
      self?.startTabBar(selectedTabIndex: previousTab)
    }
  }

  private func applyInitialDarkMode() {
    // Dark Mode ayarı hiç set edilmediyse, sistemin modunu kaydet
    if UserDefaults.standard.object(forKey: "dark_mode") == nil {
      let systemIsDark = UITraitCollection.current.userInterfaceStyle == .dark
      UserDefaults.standard.set(systemIsDark, forKey: "dark_mode")
      window.overrideUserInterfaceStyle = systemIsDark ? .dark : .light
    } else {
      let isDarkMode = UserDefaults.standard.bool(forKey: "dark_mode")
      window.overrideUserInterfaceStyle = isDarkMode ? .dark : .light
    }
  }
}
