//
//  SheetContentGuide.swift
//  Snooker
//
//  How wide the content of a sheet may be. A closed iPhone Duo keeps its clock
//  and camera at the side: a sheet that fills the screen stays clear of them,
//  one that only covers the lower half has nothing beside it to avoid.
//

import UIKit

final class SheetContentGuide: UILayoutGuide, UISheetPresentationControllerDelegate {

    private var toEdges: [NSLayoutConstraint] = []
    private var toSafeArea: [NSLayoutConstraint] = []

    /// Call once, before the sheet is on screen.
    func install(in controller: UIViewController) {
        guard let view = controller.view else { return }
        view.addLayoutGuide(self)
        toEdges = [leadingAnchor.constraint(equalTo: view.leadingAnchor), trailingAnchor.constraint(equalTo: view.trailingAnchor)]
        toSafeArea = [leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
                      trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor)]
        controller.sheetPresentationController?.delegate = self
        update(for: controller.sheetPresentationController)
    }

    private func update(for sheet: UISheetPresentationController?) {
        // Without a choice yet, a sheet opens at its smallest height.
        let isLow = sheet.map { ($0.selectedDetentIdentifier ?? .medium) == .medium } ?? false
        NSLayoutConstraint.deactivate(isLow ? toSafeArea : toEdges)
        NSLayoutConstraint.activate(isLow ? toEdges : toSafeArea)
    }

    func sheetPresentationControllerDidChangeSelectedDetentIdentifier(_ sheet: UISheetPresentationController) {
        update(for: sheet)
        UIView.animate(withDuration: 0.25) { self.owningView?.layoutIfNeeded() }
    }
}
