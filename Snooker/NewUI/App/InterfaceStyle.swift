//
//  InterfaceStyle.swift
//  Snooker
//
//  Which of the app's two interfaces is on screen. The classic one is kept
//  intact for people who prefer it; Settings → "Use Classic Design" switches.
//

import Foundation

enum InterfaceStyle {

    private static let classicKey = "use_classic_ui"

    /// Off by default: the new interface is what people get unless they opt out.
    static var usesClassic: Bool {
        get { UserDefaults.standard.bool(forKey: classicKey) }
        set {
            guard newValue != usesClassic else { return }
            UserDefaults.standard.set(newValue, forKey: classicKey)
            NotificationCenter.default.post(name: .interfaceStyleChanged, object: nil)
        }
    }
}

extension Notification.Name {
    static let interfaceStyleChanged = Notification.Name("interfaceStyleChanged")
}

/// What AppCoordinator needs from a tab bar, whichever interface built it.
/// Both keep the same five tabs in the same order, so an index carries over.
protocol TabShellCoordinator: Coordinator {
    var initialTabIndex: Int { get set }
    var selectedTabIndex: Int { get }
}

extension MainTabBarCoordinator: TabShellCoordinator {}
