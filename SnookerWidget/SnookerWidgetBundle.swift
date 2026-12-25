//
//  SnookerWidgetBundle.swift
//  SnookerWidget
//
//  Created by Tayfun Susamcioglu on 5.06.2026.
//

import WidgetKit
import SwiftUI

@main
struct SnookerWidgetBundle: WidgetBundle {
    var body: some Widget {
        MatchWidget()
        SnookerWidgetLiveActivity()
    }
}
