//
//  TournamentDaysCoordinator.swift
//  Snooker
//

import SwiftUI
import UIKit

final class TournamentDaysCoordinator: Coordinator {

    private weak var navigationController: UINavigationController?
    /// Match detail, player card and bracket are reached the way Home always has.
    private let routes: HomeCoordinator

    init(navigationController: UINavigationController) {
        self.navigationController = navigationController
        routes = HomeCoordinator(navigationController: navigationController)
    }

    /// The tab's root: whichever tournament is on, or comes next.
    func start() {
        navigationController?.setViewControllers([makePage(tournamentID: nil)], animated: false)
    }

    /// One tournament, on top of the season.
    func push(tournamentID: String) {
        navigationController?.pushViewController(makePage(tournamentID: tournamentID), animated: true)
    }

    private func makePage(tournamentID: String?) -> UIViewController {
        TournamentDaysController(viewModel: TournamentDaysViewModel(tournamentID: tournamentID), coordinator: self)
    }

    fileprivate func openMatch(_ id: String, in viewModel: TournamentDaysViewModel) {
        guard let match = viewModel.match(id: id) else { return }
        var presentation = HomeCellPresentation(match: match)
        presentation.tournamentName = match.tournamentName ?? viewModel.rawName
        routes.handle(route: .matchDetail(presentation: presentation))
    }

    fileprivate func openPlayer(_ player: StagePlayer, in viewModel: TournamentDaysViewModel) {
        guard let presentation = viewModel.presentation(of: player) else { return }
        routes.handle(route: .playerDetail(presentation: presentation))
    }

    fileprivate func openDraw(of viewModel: TournamentDaysViewModel, from source: UIView?) {
        routes.showBracket(matches: viewModel.matches, title: viewModel.rawName, from: source)
    }
}

/// Holds its coordinator, so a pushed page needs no other owner.
final class TournamentDaysController: UIHostingController<TournamentDaysView> {

    private let viewModel: TournamentDaysViewModel
    private let coordinator: TournamentDaysCoordinator

    init(viewModel: TournamentDaysViewModel, coordinator: TournamentDaysCoordinator) {
        self.viewModel = viewModel
        self.coordinator = coordinator
        super.init(rootView: TournamentDaysView(
            viewModel: viewModel,
            onMatch: { [weak coordinator] in coordinator?.openMatch($0, in: viewModel) },
            onPlayer: { [weak coordinator] in coordinator?.openPlayer($0, in: viewModel) },
            onDraw: { [weak coordinator] in coordinator?.openDraw(of: viewModel, from: $0) }
        ))
        navigationItem.largeTitleDisplayMode = .never
        let clear = UINavigationBarAppearance()
        clear.configureWithTransparentBackground()
        navigationItem.standardAppearance = clear
        navigationItem.scrollEdgeAppearance = clear
    }

    @MainActor required dynamic init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private var isRoot: Bool { navigationController?.viewControllers.first === self }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // The page has its own title; the bar is only there to go back.
        navigationController?.setNavigationBarHidden(isRoot, animated: animated)
        viewModel.startFollowing()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
        viewModel.stopFollowing()
    }
}
