//
//  SeasonHubCoordinator.swift
//  Snooker
//

import SwiftUI
import UIKit

final class SeasonHubCoordinator: Coordinator {
    private weak var navigationController: UINavigationController?
    private var pushed: Coordinator?

    init(navigationController: UINavigationController) {
        self.navigationController = navigationController
    }

    func start() {
        let viewModel = SeasonHubViewModel()
        let view = SeasonHubView(
            viewModel: viewModel,
            onOpenEvent: { [weak self] in self?.openTournament(id: $0) },
            onOpenAll: { [weak self] in self?.openAllEvents() }
        )
        navigationController?.setViewControllers([SeasonHubController(rootView: view, viewModel: viewModel)], animated: false)
    }

    private func openTournament(id: String) {
        guard let navigationController else { return }
        TournamentDaysCoordinator(navigationController: navigationController).push(tournamentID: id)
    }

    // The full list is still the classic screen.
    private func openAllEvents() {
        guard let navigationController else { return }
        let viewController = SeasonListBuilder.make()
        viewController.navigationItem.largeTitleDisplayMode = .never
        let coordinator = SeasonListCoordinator(navigationController: navigationController)
        coordinator.mainViewController = viewController
        viewController.coordinator = coordinator
        pushed = coordinator
        navigationController.pushViewController(viewController, animated: true)
    }
}

/// Hides the navigation bar for the full-bleed header, and keeps the status
/// bar readable on whichever colour the selected champion brings.
final class SeasonHubController: UIHostingController<SeasonHubView> {
    private let viewModel: SeasonHubViewModel

    init(rootView: SeasonHubView, viewModel: SeasonHubViewModel) {
        self.viewModel = viewModel
        super.init(rootView: rootView)
        trackStatusBar()
    }

    @MainActor required dynamic init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        viewModel.selectedStyle.prefersLightInk ? .lightContent : .darkContent
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
        viewModel.refresh()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }

    private func trackStatusBar() {
        withObservationTracking { _ = viewModel.selectedStyle } onChange: { [weak self] in
            Task { @MainActor in
                self?.setNeedsStatusBarAppearanceUpdate()
                self?.trackStatusBar()
            }
        }
    }
}
