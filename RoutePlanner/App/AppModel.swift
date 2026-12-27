//
//  AppModel.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import Foundation
import Observation
import SwiftData

/// Holds the open store: the real one on disk or the demo one in memory.
@MainActor
@Observable
final class AppModel {
    struct Session {
        let id = UUID()
        let container: ModelContainer
        let dispatcher: Dispatcher
    }

    let settings = AppSettings()
    private(set) var session: Session?
    private(set) var isDemo = false

    init() {
        open(demo: false)
    }

    func eraseAll() {
        session = nil
        settings.reset()
        Storage.removeFiles()
        open(demo: false)
    }

    func open(demo: Bool) {
        CourierActivity.end()
        guard let container = try? Storage.container(inMemory: demo) else {
            session = nil
            return
        }
        isDemo = demo
        if demo {
            DemoData.fill(container.mainContext)
        } else if settings.retention > 0 {
            let limit = Date.now.addingTimeInterval(-Double(settings.retention) * 86_400)
            try? ClientData.forgetClients(closedBefore: limit, in: container.mainContext)
        }
        let dispatcher = Dispatcher(context: container.mainContext, settings: settings, isDemo: demo)
        session = Session(container: container, dispatcher: dispatcher)
        Task {
            await dispatcher.refreshLegs()
            dispatcher.updateActivity()
        }
    }
}
