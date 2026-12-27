//
//  DispatcherTests.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import Foundation
import RasonCore
import SwiftData
import Testing
@testable import RoutePlanner

@MainActor
struct DispatcherTests {
    private let container: ModelContainer
    private let dispatcher: Dispatcher

    init() throws {
        container = try Storage.container(inMemory: true)
        DemoData.fill(container.mainContext)
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        let settings = AppSettings(defaults: defaults)
        settings.usesLiveActivity = false
        dispatcher = Dispatcher(context: container.mainContext, settings: settings, isDemo: true)
    }

    private var orders: [ShopOrder] {
        get throws { try container.mainContext.fetch(FetchDescriptor<ShopOrder>(sortBy: [SortDescriptor(\.createdAt)])) }
    }

    private func shipment(_ origin: String) throws -> Shipment {
        try #require(try container.mainContext.fetch(FetchDescriptor<Shipment>()).first { $0.origin == origin })
    }

    private func startDay() async throws -> WorkDay {
        let china = try shipment("Китай")
        let missing = try #require(china.sortedOrders.first)
        dispatcher.receive(china, marks: [missing.id: .missing])
        try await dispatcher.buildRoute()
        dispatcher.start(float: Money(somoni: 500))
        return try #require(dispatcher.today)
    }

    @Test func missingParcelStaysOutOfTheRoute() async throws {
        let day = try await startDay()
        #expect(day.stops.filter { $0.kind == .delivery }.count == 11)
        #expect(day.stops.allSatisfy { $0.order?.availability != .missing })
        #expect(day.metresAfter <= day.metresBefore)
    }

    @Test func parcelsAreDeliveredAfterThePickup() async throws {
        let day = try await startDay()
        let pickup = try #require(day.stops.first { $0.kind == .pickup })
        for stop in day.stops where stop.order?.availability == .atDepot {
            #expect(stop.position > pickup.position)
        }
        #expect(day.route.last?.kind == .dropOff)
    }

    @Test func wholeDayMatchesTheCash() async throws {
        let day = try await startDay()
        var cash = Money.zero, transfers = Money.zero, turn = 0
        while let stop = day.nextStop, stop.kind != .dropOff {
            dispatcher.arrive()
            #expect(day.isAtStop)
            if stop.kind == .pickup {
                await dispatcher.pickUp(marks: [:], paid: Money(somoni: 340), method: .cash)
                continue
            }
            let amount = try #require(stop.order?.amount)
            if turn % 4 == 3 {
                await dispatcher.refuse()
            } else if turn % 2 == 0 {
                cash = cash + amount
                await dispatcher.deliver(paidBy: .cash)
            } else {
                transfers = transfers + amount
                await dispatcher.deliver(paidBy: .transfer)
            }
            turn += 1
        }
        #expect(turn == 11)
        #expect(day.total.cash == cash)
        #expect(day.total.transfers == transfers)
        #expect(day.total.expected == Money(somoni: 160) + cash)
        dispatcher.arrive()
        dispatcher.closeDay(counted: day.total.expected)
        #expect(day.total.difference == .zero)
        #expect(dispatcher.today == nil)
    }

    @Test func undoBringsBackTheOrderAndTheMoney() async throws {
        let day = try await startDay()
        while day.nextStop?.kind == .pickup {
            dispatcher.arrive()
            await dispatcher.pickUp(marks: [:], paid: .zero, method: .cash)
        }
        let stop = try #require(day.nextStop)
        dispatcher.arrive()
        await dispatcher.deliver(paidBy: .cash)
        #expect(day.total.cash > .zero)
        await dispatcher.undoLast()
        #expect(day.nextStop === stop)
        #expect(day.isAtStop)
        #expect(stop.order?.delivery == .waiting)
        #expect(day.total.cash == .zero)
        #expect(!dispatcher.canUndo)
    }

    @Test func postponedClientIsVisitedLast() async throws {
        let day = try await startDay()
        while day.nextStop?.kind == .pickup {
            dispatcher.arrive()
            await dispatcher.pickUp(marks: [:], paid: .zero, method: .cash)
        }
        let stop = try #require(day.nextStop)
        dispatcher.arrive()
        await dispatcher.postpone()
        let route = day.route
        #expect(day.nextStop !== stop)
        #expect(route[route.count - 2] === stop)
        #expect(route.last?.kind == .dropOff)
        #expect(Set(route.map(\.position)).count == route.count)
    }

    @Test func newOrderJoinsTheRouteOnTheWay() async throws {
        let day = try await startDay()
        let next = day.nextStop
        let order = ShopOrder(client: "Тест", phone: "", landmark: "", point: Coordinate(longitude: 68.781, latitude: 38.571), amount: Money(somoni: 50))
        await dispatcher.add(order, to: nil)
        #expect(day.ahead.contains { $0.order === order })
        #expect(day.route.last?.kind == .dropOff)
        #expect(next != nil)
    }

    @Test func refundLeavesTheCash() async throws {
        let order = try #require(try orders.first)
        await dispatcher.deliverNow(order, paidBy: .cash)
        #expect(dispatcher.today?.total.expected == order.amount)
        dispatcher.refund(order, by: .cash)
        #expect(order.delivery == .returned)
        #expect(dispatcher.today?.total.expected == .zero)
    }

    @Test func oldClientsAreForgottenButSumsStay() async throws {
        let order = try #require(try orders.first)
        await dispatcher.deliverNow(order, paidBy: .cash)
        let expected = dispatcher.today?.total.expected
        try ClientData.forgetClients(closedBefore: .now.addingTimeInterval(1), in: container.mainContext)
        #expect(order.client.isEmpty && order.phone.isEmpty && order.landmark.isEmpty && order.point == nil)
        #expect(dispatcher.today?.total.expected == expected)
        #expect(try orders.contains { !$0.client.isEmpty })
    }

    @Test func deleteRemovesEverything() async throws {
        _ = try await startDay()
        try ClientData.deleteEverything(in: container.mainContext)
        #expect(try orders.isEmpty)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<WorkDay>()) == 0)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<RouteStop>()) == 0)
    }

    @Test func deleteLeavesNoFiles() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "test.store")
        let store = try ModelContainer(for: Storage.schema, configurations: ModelConfiguration(schema: Storage.schema, url: url))
        store.mainContext.insert(ShopOrder(client: "Имя", phone: "+992 00 000 00 00", landmark: "", point: nil, amount: .zero))
        try store.mainContext.save()
        #expect(try !FileManager.default.contentsOfDirectory(atPath: folder.path()).isEmpty)
        Storage.removeFiles(at: url)
        let left = try FileManager.default.contentsOfDirectory(atPath: folder.path())
        #expect(!left.contains { $0.hasPrefix("test.store") })
    }
}
