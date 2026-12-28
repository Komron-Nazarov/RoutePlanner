//
//  NavigationTests.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 28/12/26.
//

import Foundation
import RasonCore
import SwiftData
import Testing
@testable import RoutePlanner

@MainActor
struct NavigationTests {
    private func demo(courier: Bool = false) throws -> (Dispatcher, AppSettings) {
        let container = try Storage.container(inMemory: true)
        DemoData.fill(container.mainContext)
        let settings = AppSettings(defaults: try #require(UserDefaults(suiteName: UUID().uuidString)))
        settings.usesLiveActivity = false
        let server = DemoTrackingServer()
        let dispatcher = Dispatcher(
            context: container.mainContext, settings: settings, isDemo: true,
            publisher: courier ? TrackingPublisher(server: server) : nil, demoCourier: courier ? DemoCourier(server: server) : nil
        )
        return (dispatcher, settings)
    }

    private func next(_ dispatcher: Dispatcher) throws -> NextAction {
        let orders = try dispatcher.context.fetch(FetchDescriptor<ShopOrder>())
        let shipments = try dispatcher.context.fetch(FetchDescriptor<Shipment>())
        return WorkState(hasShop: dispatcher.shop != nil, day: dispatcher.today, orders: orders, shipments: shipments).next
    }

    @Test func nextActionFollowsTheDay() async throws {
        let (dispatcher, _) = try demo()
        #expect(try next(dispatcher) == .receive)
        let china = try #require(try dispatcher.context.fetch(FetchDescriptor<Shipment>()).first { $0.origin == "Китай" })
        dispatcher.receive(china, marks: [:])
        #expect(try next(dispatcher) == .buildRoute)
        try await dispatcher.buildRoute()
        #expect(try next(dispatcher) == .start)
        dispatcher.start(float: .zero)
        #expect(try next(dispatcher) == .drive)
    }

    @Test func nextActionLeadsToTheRightTab() throws {
        let navigation = SellerNavigation(tab: .orders)
        navigation.perform(.buildRoute, orders: [], shipments: [])
        #expect(navigation.tab == .map)
        #expect(navigation.wantsRoute)
        navigation.perform(.countCash, orders: [], shipments: [])
        #expect(navigation.tab == .cash)
        navigation.perform(.waitForBatch, orders: [], shipments: [])
        #expect(navigation.tab == .shipments)
        navigation.perform(.addOrder, orders: [], shipments: [])
        #expect(navigation.sheet?.id == "newOrder")
    }

    @Test func hintsAreShownOnceAndCanBeStartedAgain() throws {
        #expect(ExampleHint.current(next: .receive, isAtStop: false, stop: nil, seen: []) == .receive)
        #expect(ExampleHint.current(next: .receive, isAtStop: false, stop: nil, seen: ["receive"]) == nil)
        #expect(ExampleHint.current(next: .drive, isAtStop: false, stop: .delivery, seen: []) == nil)
        #expect(ExampleHint.current(next: .drive, isAtStop: true, stop: .delivery, seen: []) == .pay)
        #expect(ExampleHint.current(next: .drive, isAtStop: true, stop: .pickup, seen: []) == nil)
        #expect(ExampleHint.current(next: .countCash, isAtStop: true, stop: .dropOff, seen: []) == .cash)
        let name = UUID().uuidString
        let settings = AppSettings(defaults: try #require(UserDefaults(suiteName: name)))
        settings.seenHints = ["receive"]
        #expect(AppSettings(defaults: try #require(UserDefaults(suiteName: name))).seenHints == ["receive"])
    }

    /// Leaving the example from the client's screen used to crash: the courier went on in a closed store.
    @Test func courierStopsWithTheExample() async throws {
        var dispatcher: Dispatcher? = try demo(courier: true).0
        try await dispatcher?.buildRoute()
        dispatcher?.start(float: .zero)
        let courier = try #require(dispatcher?.demoCourier)
        let order = try #require(dispatcher?.today?.clientToWatch)
        courier.play(until: order)
        try await Task.sleep(for: .milliseconds(300))
        courier.stop()
        dispatcher = nil
        try await Task.sleep(for: .milliseconds(700))
        #expect(dispatcher == nil)
    }
}
