//
//  WidgetBridge.swift
//  Snooker
//
//  Tells the widget extension what it cannot find out itself: where the
//  backend is, the app's language and which interface is in use.
//

import Foundation
import WidgetKit

enum WidgetBridge {

    static func start() {
        publish()
        for name in [Notification.Name.appLanguageChanged, .interfaceStyleChanged] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated {
                    publish()
                    LiveActivityManager.shared.redrawAll()
                }
            }
        }
    }

    /// Also called when the app is left, so the widget catches up with what was just on screen.
    static func reload() { WidgetCenter.shared.reloadAllTimelines() }

    private static func publish() {
        SharedStore.publish(
            backendURL: SupabaseConfig.projectURL,
            backendKey: SupabaseConfig.apiKey,
            language: LanguageManager.shared.selection.storedValue,
            usesClassic: InterfaceStyle.usesClassic
        )
        reload()
    }
}
