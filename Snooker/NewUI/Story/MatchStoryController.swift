//
//  MatchStoryController.swift
//  Snooker
//

import SwiftUI
import UIKit

final class MatchStoryController: UIHostingController<MatchStoryView> {

    private let model: MatchStoryModel
    private let onHeadToHead: () -> Void
    private var hasAppeared = false

    init(match: MatchDetailPresentation, onHome: @escaping () -> Void, onAway: @escaping () -> Void, onHeadToHead: @escaping () -> Void) {
        let model = MatchStoryModel(match: match)
        self.model = model
        self.onHeadToHead = onHeadToHead
        super.init(rootView: MatchStoryView(model: model, onHome: onHome, onAway: onAway))
        hidesBottomBarWhenPushed = true
        navigationItem.largeTitleDisplayMode = .never
        let clear = UINavigationBarAppearance()
        clear.configureWithTransparentBackground()
        navigationItem.standardAppearance = clear
        navigationItem.scrollEdgeAppearance = clear
        if model.home != nil, model.away != nil {
            let button = UIBarButtonItem(image: UIImage(systemName: "person.2.fill"), primaryAction: UIAction { [weak self] _ in self?.onHeadToHead() })
            button.image = UIImage(systemName: "person.2.fill")
            button.accessibilityLabel = L10n.MatchDetail.headToHead
            navigationItem.rightBarButtonItem = button
        }
    }

    @MainActor required dynamic init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
        model.startFollowing()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if !hasAppeared { redrawBarButtonsOnPad() }
        hasAppeared = true
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        model.stopFollowing()
    }
}
