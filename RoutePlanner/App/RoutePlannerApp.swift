//
//  RoutePlannerApp.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import SwiftUI

@main
struct RoutePlannerApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(model.settings)
                .preferredColorScheme(model.settings.theme.colorScheme)
                .tint(Theme.delivery)
        }
    }
}
