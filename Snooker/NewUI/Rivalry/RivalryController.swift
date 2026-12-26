//
//  RivalryController.swift
//  Snooker
//

import SwiftUI
import UIKit

final class RivalryController: UIHostingController<RivalryView> {

    /// Nil unless both players are known.
    init?(header: HeadToHeadHeaderPresentation, navigationController: UINavigationController) {
        guard let model = RivalryModel(header: header) else { return nil }
        let players = PlayerStageCoordinator(navigationController: navigationController)
        super.init(rootView: RivalryView(
            model: model,
            onPlayer: { players.push([model.details(of: $0)]) },
            onMeeting: { [weak navigationController] meeting in
                guard let navigationController else { return }
                let detail = HomeCellPresentation(match: MatchDTO(meeting: meeting.match)).matchDetailPresentation()
                let isSameWay = meeting.match.homePlayerId == model.home.id
                navigationController.pushViewController(MatchStoryController(
                    match: detail,
                    onHome: { players.push([model.details(of: isSameWay ? .home : .away)]) },
                    onAway: { players.push([model.details(of: isSameWay ? .away : .home)]) },
                    // These two were compared a page ago.
                    onHeadToHead: { [weak navigationController] in navigationController?.popViewController(animated: true) }
                ), animated: true)
            }
        ))
        hidesBottomBarWhenPushed = true
        navigationItem.largeTitleDisplayMode = .never
        let clear = UINavigationBarAppearance()
        clear.configureWithTransparentBackground()
        navigationItem.standardAppearance = clear
        navigationItem.scrollEdgeAppearance = clear
    }

    @MainActor required dynamic init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }
}
