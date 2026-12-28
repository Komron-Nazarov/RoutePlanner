//
//  AppModel.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import Foundation
import Observation
import RasonCore
import SwiftData

/// Holds the open store: the real one on disk or the demo one in memory.
@MainActor
@Observable
final class AppModel {
    struct Session {
        let id = UUID()
        let container: ModelContainer
        let dispatcher: Dispatcher
        /// What the client screens of this session read.
        let tracking: (any TrackingServer)?
    }

    let settings = AppSettings()
    /// Says why there is no server, when there is none.
    let keys: Result<TrackingKeys, TrackingKeys.Problem>
    /// Lives as long as the app: the demo must not stop the queue of the real day.
    let publisher: TrackingPublisher
    /// A link that was opened and not shown yet.
    var openedCode: TrackingCode?
    private(set) var session: Session?
    private(set) var isDemo = false
    /// Whose day the example shows.
    private(set) var exampleSide = AppRole.seller
    private(set) var navigation = SellerNavigation(tab: .orders)
    private var tabBeforeExample: SellerNavigation.Tab?

    init() {
        let info = Bundle.main.infoDictionary
        keys = TrackingKeys.read(address: info?["SUPABASE_URL"] as? String, key: info?["SUPABASE_ANON_KEY"] as? String)
        publisher = TrackingPublisher(
            server: (try? keys.get()).map(SupabaseTrackingServer.init),
            file: TrackingPublisher.defaultFile, watchesNetwork: true
        )
        open(demo: false)
    }

    func openExample(as side: AppRole) {
        if !isDemo { tabBeforeExample = settings.role == .seller ? navigation.tab : nil }
        exampleSide = side
        open(demo: true)
    }

    /// Back to where the person was. The real data and a started route wait on the disk.
    func leaveExample() {
        open(demo: false)
        if let tabBeforeExample { navigation.tab = tabBeforeExample }
        tabBeforeExample = nil
    }

    func eraseAll() {
        session = nil
        publisher.wipe()
        settings.reset()
        Storage.removeFiles()
        open(demo: false)
    }

    private func open(demo: Bool) {
        CourierActivity.end()
        session?.dispatcher.demoCourier?.stop()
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
        let server = demo ? DemoTrackingServer() : nil
        let dispatcher = Dispatcher(
            context: container.mainContext, settings: settings, isDemo: demo,
            publisher: server.map { TrackingPublisher(server: $0) } ?? publisher,
            demoCourier: server.map(DemoCourier.init)
        )
        session = Session(container: container, dispatcher: dispatcher, tracking: server ?? publisher.server)
        // The map says something only when there is something to carry.
        let orders = (try? container.mainContext.fetch(FetchDescriptor<ShopOrder>())) ?? []
        navigation = SellerNavigation(tab: dispatcher.today?.nextStop != nil || orders.contains(where: \.isReady) ? .map : .orders)
        Task {
            await dispatcher.refreshLegs()
            dispatcher.announce()
        }
    }
}
