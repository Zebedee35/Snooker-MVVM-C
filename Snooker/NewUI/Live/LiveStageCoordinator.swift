//
//  LiveStageCoordinator.swift
//  Snooker
//

import SwiftUI
import UIKit

final class LiveStageCoordinator: Coordinator {

    private weak var navigationController: UINavigationController?
    /// Match detail and player card are reached the way Live always has.
    private let routes: LiveScoreCoordinator

    init(navigationController: UINavigationController) {
        self.navigationController = navigationController
        routes = LiveScoreCoordinator(navigationController: navigationController)
    }

    func start() {
        let model = LiveStageModel()
        model.onRoute = { [weak self] in self?.routes.handle(route: $0) }
        let view = LiveStageView(model: model) { [weak self] in self?.openTournament(id: $0) }
        navigationController?.setViewControllers([LiveStageController(rootView: view, model: model)], animated: false)
    }

    private func openTournament(id: String) {
        guard let navigationController else { return }
        TournamentDaysCoordinator(navigationController: navigationController).push(tournamentID: id)
    }
}

final class LiveStageController: UIHostingController<LiveStageView> {

    private let model: LiveStageModel

    init(rootView: LiveStageView, model: LiveStageModel) {
        self.model = model
        super.init(rootView: rootView)
    }

    @MainActor required dynamic init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
        model.startFollowing()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
        model.stopFollowing()
    }
}
