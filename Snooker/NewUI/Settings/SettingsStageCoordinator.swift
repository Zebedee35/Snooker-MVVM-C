//
//  SettingsStageCoordinator.swift
//  Snooker
//

import Observation
import SwiftUI
import UIKit

final class SettingsStageCoordinator: Coordinator {

    private weak var navigationController: UINavigationController?
    /// Everything behind a row is reached the way Settings always has.
    private let routes: SettingsCoordinator
    private var model: SettingsStageModel?

    init(navigationController: UINavigationController) {
        self.navigationController = navigationController
        routes = SettingsCoordinator(navigationController: navigationController)
    }

    func start() {
        let model = SettingsStageModel { [routes] in routes.handle(route: $0) }
        self.model = model
        navigationController?.setViewControllers([SettingsStageController(rootView: SettingsStageView(model: model))], animated: false)
    }
}

/// The classic screen's settings, republished for SwiftUI.
@Observable
final class SettingsStageModel: SettingsViewModelDelegate {

    private(set) var sections: [SettingsSection]
    private(set) var nickname: String?
    var version: String { source.appVersion }

    @ObservationIgnored private let source = SettingsViewModel()
    @ObservationIgnored private let onRoute: (SettingsRoute) -> Void

    init(onRoute: @escaping (SettingsRoute) -> Void) {
        self.onRoute = onRoute
        sections = source.sections
        nickname = AuthManager.shared.nickname
        source.delegate = self
    }

    func select(_ item: SettingsItem) { source.handleSelection(item: item) }

    func toggle(_ item: SettingsItem, isOn: Bool) {
        source.handleToggle(item: item, isOn: isOn)
        refresh()
    }

    /// Also picks up a name changed on the profile page.
    func refresh() {
        sections = source.sections
        nickname = AuthManager.shared.nickname
    }

    // MARK: SettingsViewModelDelegate

    func settingsDidUpdate() { refresh() }
    func navigateTo(route: SettingsRoute) { onRoute(route) }
}

final class SettingsStageController: UIHostingController<SettingsStageView> {

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        rootView.model.refresh()
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }
}
