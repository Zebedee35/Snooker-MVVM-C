//
//  SeasonHubCoordinator.swift
//  Snooker
//

import SwiftUI
import UIKit

final class SeasonHubCoordinator: Coordinator {
    private weak var navigationController: UINavigationController?

    init(navigationController: UINavigationController) {
        self.navigationController = navigationController
    }

    func start() {
        let viewModel = SeasonHubViewModel()
        let view = SeasonHubView(
            viewModel: viewModel,
            onOpenEvent: { [weak self] in self?.openTournament(id: $0) },
            onOpenAll: { [weak self] in self?.openAllEvents(of: viewModel.season) }
        )
        navigationController?.setViewControllers([SeasonHubController(rootView: view, viewModel: viewModel)], animated: false)
    }

    private func openTournament(id: String) {
        guard let navigationController else { return }
        TournamentDaysCoordinator(navigationController: navigationController).push(tournamentID: id)
    }

    private func openAllEvents(of season: SeasonsDTO?) {
        navigationController?.pushViewController(SeasonEventsController(season: season) { [weak self] in self?.openTournament(id: $0) }, animated: true)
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
