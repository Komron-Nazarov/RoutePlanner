//
//  TrackingPublisherTests.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 28/12/26.
//

import Foundation
import RasonCore
import SwiftData
import Testing
@testable import RoutePlanner

/// A server that can lose the network and refuse orders.
private actor FakeServer: TrackingServer {
    private(set) var rows: [UUID: TrackingUpdate] = [:]
    private(set) var published: [[TrackingUpdate]] = []
    private(set) var positions: [Coordinate] = []
    private(set) var wipes = 0
    private var failure: TrackingError?
    private var refused: Set<UUID> = []

    func fail(_ error: TrackingError?) { failure = error }
    func refuse(_ id: UUID) { refused.insert(id) }

    func publish(_ updates: [TrackingUpdate]) throws {
        if let failure { throw failure }
        if updates.contains(where: { refused.contains($0.id) }) { throw TrackingError.rejected }
        published.append(updates)
        for update in updates { rows[update.id] = update }
    }

    func remove(_ ids: [UUID]) throws {
        if let failure { throw failure }
        for id in ids { rows[id] = nil }
    }

    func removeEverything() throws {
        if let failure { throw failure }
        rows = [:]
        wipes += 1
    }

    func report(_ position: Coordinate) { positions.append(position) }
    func tracking(_ code: TrackingCode) throws -> TrackingSnapshot { throw TrackingError.unknownCode }
    func changes(_ code: TrackingCode) -> AsyncStream<Void> { AsyncStream { $0.finish() } }
}

@MainActor
private func eventually(_ condition: () async throws -> Bool) async throws -> Bool {
    for _ in 0..<400 {
        if try await condition() { return true }
        try await Task.sleep(for: .milliseconds(5))
    }
    return false
}

/// The whole way from a tap of the seller to a row on the server.
@MainActor
struct TrackingPublisherTests {
    private let container: ModelContainer
    private let settings: AppSettings
    private let server = FakeServer()
    private let publisher: TrackingPublisher
    private let dispatcher: Dispatcher

    init() throws {
        container = try Storage.container(inMemory: true)
        DemoData.fill(container.mainContext)
        settings = AppSettings(defaults: try #require(UserDefaults(suiteName: UUID().uuidString)))
        settings.usesLiveActivity = false
        settings.shop = DemoData.shop
        settings.shopName = "Rason"
        settings.shopPhone = "+992"
        // Never tries again by itself, only when a test says that the network is back.
        publisher = TrackingPublisher(server: server, pause: { _ in try await Task.sleep(for: .seconds(3_600)) })
        dispatcher = Dispatcher(context: container.mainContext, settings: settings, isDemo: false, publisher: publisher)
    }

    private func startDay() async throws -> WorkDay {
        try await buildRoute()
        dispatcher.start(float: .zero)
        return try #require(dispatcher.today)
    }

    private func buildRoute() async throws {
        let china = try #require(try container.mainContext.fetch(FetchDescriptor<Shipment>()).first { $0.origin == "Китай" })
        dispatcher.receive(china, marks: [:])
        try await dispatcher.buildRoute()
    }

    private func settle() async throws {
        #expect(try await eventually { publisher.waitingCount == 0 })
    }

    private func status(_ order: ShopOrder?) async throws -> TrackingStatus? {
        await server.rows[try #require(order).id]?.status
    }

    @Test func orderIsPublishedWhenItGetsOnTheRoute() async throws {
        #expect(publisher.waitingCount == 0)
        try await buildRoute()
        try await settle()
        let day = try #require(dispatcher.today)
        let orders = day.route.compactMap(\.order)
        let rows = await server.rows
        #expect(rows.count == orders.count)
        #expect(Set(rows.values.map(\.code)).count == orders.count)
        #expect(orders.allSatisfy { rows[$0.id]?.code == $0.trackingCode })
        #expect(rows.values.allSatisfy { $0.stopsBefore == nil && $0.arrival == nil && $0.shopName == "Rason" })
        #expect(Set(rows.values.map(\.status)) == [.accepted, .pickedUp])
    }

    @Test func everyActionMovesTheQueue() async throws {
        let day = try await startDay()
        while day.nextStop?.kind != .pickup {
            dispatcher.arrive()
            await dispatcher.deliver(paidBy: .cash)
        }
        dispatcher.arrive()
        try await settle()
        let atDepot = try #require(day.ahead.compactMap(\.order).first { $0.availability == .atDepot })
        #expect(try await status(atDepot) == .accepted)
        await dispatcher.pickUp(marks: [:], paid: .zero, method: .cash)
        try await settle()

        let ahead = day.ahead.compactMap(\.order)
        #expect(try await status(ahead[0]) == .next)
        #expect(try await status(ahead[1]) == .onTheWay)
        let rows = await server.rows
        #expect(ahead.indices.allSatisfy { rows[ahead[$0].id]?.stopsBefore == $0 })
        let times = ahead.compactMap { rows[$0.id]?.arrival }
        #expect(times.count == ahead.count && times == times.sorted())

        dispatcher.arrive()
        await dispatcher.refuse()
        try await settle()
        #expect(try await status(ahead[0]) == .refused)
        #expect(try await status(ahead[1]) == .next)
    }

    @Test func undoBringsTheStatusBack() async throws {
        let day = try await startDay()
        let first = try #require(day.nextStop?.order)
        dispatcher.arrive()
        await dispatcher.deliver(paidBy: .transfer)
        try await settle()
        #expect(try await status(first) == .delivered)
        #expect(await server.rows[first.id]?.payment == .transfer)
        await dispatcher.undoLast()
        try await settle()
        #expect(try await status(first) == .next)
        #expect(await server.rows[first.id]?.payment == nil)
    }

    @Test func laterMeansPostponedUntilTheTurnComes() async throws {
        let day = try await startDay()
        let stop = try #require(day.nextStop), order = stop.order
        dispatcher.arrive()
        await dispatcher.postpone()
        try await settle()
        #expect(try await status(order) == .postponed)
        await dispatcher.undoLast()
        try await settle()
        #expect(try await status(order) == .next)
        #expect(!stop.isPostponed)

        await dispatcher.postpone()
        while day.nextStop !== stop {
            dispatcher.arrive()
            if day.nextStop?.kind == .pickup {
                await dispatcher.pickUp(marks: [:], paid: .zero, method: .cash)
            } else {
                await dispatcher.deliver(paidBy: .cash)
            }
        }
        try await settle()
        #expect(try await status(order) == .next)
    }

    @Test func closedDayPostponesWhatIsLeft() async throws {
        let day = try await startDay()
        let first = day.nextStop?.order, left = day.ahead.compactMap(\.order).last
        dispatcher.arrive()
        await dispatcher.deliver(paidBy: .cash)
        dispatcher.closeDay(counted: .zero)
        try await settle()
        #expect(try await status(first) == .delivered)
        #expect(try await status(left) == .postponed)
        #expect(await server.rows[try #require(left).id]?.stopsBefore == nil)
    }

    @Test func cancelledDraftAndRefundAreClear() async throws {
        try await buildRoute()
        let orders = try #require(dispatcher.today).route.compactMap(\.order)
        dispatcher.cancelDraft()
        try await settle()
        #expect(await server.rows.count == orders.count)
        #expect(await server.rows.values.allSatisfy { $0.status == .accepted || $0.status == .pickedUp })

        let order = orders[0]
        await dispatcher.deliverNow(order, paidBy: .cash)
        dispatcher.refund(order, by: .cash)
        try await settle()
        #expect(try await status(order) == .delivered)
    }

    @Test func deletedOrderLeavesTheServer() async throws {
        let day = try await startDay()
        try await settle()
        let order = try #require(day.ahead.compactMap(\.order).last), id = order.id
        await dispatcher.delete(order)
        try await settle()
        #expect(await server.rows[id] == nil)
    }

    @Test func missingParcelIsPostponed() async throws {
        let day = try await startDay()
        while day.nextStop?.kind != .pickup {
            dispatcher.arrive()
            await dispatcher.deliver(paidBy: .cash)
        }
        dispatcher.arrive()
        let lost = try #require(day.nextStop?.shipment?.waitingAtDepot.first)
        await dispatcher.pickUp(marks: [lost.id: .missing], paid: .zero, method: .cash)
        try await settle()
        #expect(try await status(lost) == .postponed)
    }

    @Test func workGoesOnWithoutANetwork() async throws {
        await server.fail(.offline)
        let day = try await startDay()
        let first = try #require(day.nextStop?.order)
        dispatcher.arrive()
        await dispatcher.deliver(paidBy: .cash)
        #expect(first.delivery == .delivered)
        #expect(try await eventually { publisher.problem == .offline })
        #expect(await server.rows.isEmpty)

        await server.fail(nil)
        publisher.retryNow()
        try await settle()
        #expect(publisher.problem == nil)
        #expect(try await status(first) == .delivered)
        // Only the last state goes out, not the whole history.
        #expect(await server.published.flatMap { $0 }.filter { $0.id == first.id }.count == 1)
    }

    @Test func queueSurvivesARestart() async throws {
        let file = URL.temporaryDirectory.appending(path: "\(UUID().uuidString)/outbox.json")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let update = TrackingUpdate(
            id: UUID(), code: .random(), progress: TrackingProgress(.next, stopsBefore: 0), amount: Money(somoni: 1), payment: nil,
            shopName: "", shopPhone: "", point: nil, keepDays: 7
        )
        await server.fail(.offline)
        let old = TrackingPublisher(server: server, file: file, pause: { _ in try await Task.sleep(for: .seconds(3_600)) })
        old.publish([update])
        #expect(try await eventually { old.problem == .offline })

        await server.fail(nil)
        let new = TrackingPublisher(server: server, file: file)
        #expect(new.waitingCount == 1)
        new.retryNow()
        #expect(try await eventually { new.waitingCount == 0 })
        #expect(await server.rows[update.id] == update)
        #expect(TrackingPublisher(server: server, file: file).waitingCount == 0)
    }

    @Test func erasingWaitsForTheNetworkToo() async throws {
        try await buildRoute()
        try await settle()
        await server.fail(.offline)
        publisher.wipe()
        #expect(try await eventually { publisher.problem == .offline })
        #expect(await !server.rows.isEmpty)
        await server.fail(nil)
        publisher.retryNow()
        try await settle()
        #expect(await server.rows.isEmpty)
        #expect(await server.wipes == 1)
    }

    @Test func oneRefusedOrderDoesNotStopTheRest() async throws {
        let bad = try #require(try container.mainContext.fetch(FetchDescriptor<ShopOrder>()).first(where: \.isReady))
        await server.refuse(bad.id)
        try await buildRoute()
        try await settle()
        #expect(publisher.isRejected(bad.id))
        #expect(await server.rows.count == (dispatcher.today?.route.compactMap(\.order).count ?? 0) - 1)
    }

    @Test func positionGoesOutOnlyOnTheWayAndRarely() async throws {
        try await buildRoute()
        try await settle()
        publisher.report(DemoData.depot)
        dispatcher.start(float: .zero)
        try await settle()
        publisher.report(DemoData.shop)
        publisher.report(DemoData.depot)
        #expect(try await eventually { await !server.positions.isEmpty })
        #expect(await server.positions == [DemoData.shop])
    }

    @Test func withoutKeysNothingIsCollected() async throws {
        let off = Dispatcher(context: container.mainContext, settings: settings, isDemo: false, publisher: TrackingPublisher(server: nil))
        let china = try #require(try container.mainContext.fetch(FetchDescriptor<Shipment>()).first { $0.origin == "Китай" })
        off.receive(china, marks: [:])
        try await off.buildRoute()
        off.start(float: .zero)
        #expect(off.today?.isDriving == true)
        #expect(off.today?.route.compactMap(\.order).allSatisfy { $0.trackingCode == nil } == true)
    }

    @Test func routeStartedBeforeTheKeysGetsCodesLater() async throws {
        let off = Dispatcher(context: container.mainContext, settings: settings, isDemo: false)
        try await off.buildRoute()
        off.start(float: .zero)
        await dispatcher.refreshLegs()
        dispatcher.announce()
        try await settle()
        #expect(await server.rows.count == off.today?.route.compactMap(\.order).count)
    }

    @Test func messageHasTheLinkTheCodeAndTheSum() throws {
        let order = ShopOrder(client: "", phone: "", landmark: "", point: nil, amount: Money(somoni: 240))
        let text = Messages.tracking(order: order, code: try #require(TrackingCode("AB23CD45EF67")))
        #expect(text.contains("tezroute://track/AB23CD45EF67"))
        #expect(text.contains("Сумма к оплате 240 сомони"))
        #expect(TrackingCode(anywhereIn: text)?.text == "AB23CD45EF67")
    }
}

/// The client's side, with the demo server and with a broken one.
@MainActor
struct TrackingModelTests {
    private actor Answers: TrackingServer {
        private var answer: Result<TrackingSnapshot, TrackingError>

        init(_ answer: Result<TrackingSnapshot, TrackingError>) { self.answer = answer }
        func set(_ answer: Result<TrackingSnapshot, TrackingError>) { self.answer = answer }

        func publish(_ updates: [TrackingUpdate]) {}
        func remove(_ ids: [UUID]) {}
        func removeEverything() {}
        func report(_ position: Coordinate) {}
        func tracking(_ code: TrackingCode) throws -> TrackingSnapshot { try answer.get() }
        func changes(_ code: TrackingCode) -> AsyncStream<Void> { AsyncStream { $0.finish() } }
    }

    private let code = TrackingCode.random()

    private func snapshot(_ status: TrackingStatus, van: Coordinate? = nil, at date: Date = .now) -> TrackingSnapshot {
        let update = TrackingUpdate(
            id: UUID(), code: code, progress: TrackingProgress(status, stopsBefore: 1, arrival: .now), amount: Money(somoni: 5),
            payment: nil, shopName: "", shopPhone: "", point: DemoData.shop, keepDays: 7
        )
        return TrackingSnapshot(update, courier: van.map { .init(point: $0, updatedAt: date) }, updatedAt: .now)
    }

    @Test func keepsTheOrderOnTheScreenWithoutANetwork() async {
        let ready = snapshot(.onTheWay)
        let server = Answers(.failure(.offline))
        let model = TrackingModel(code: code, server: server)
        await model.refresh()
        #expect(model.phase == .failed(.offline))
        await server.set(.success(ready))
        await model.refresh()
        #expect(model.phase == .ready(ready) && !model.isOffline)
        await server.set(.failure(.offline))
        await model.refresh()
        #expect(model.phase == .ready(ready) && model.isOffline)
        await server.set(.failure(.expired))
        await model.refresh()
        #expect(model.phase == .failed(.expired))
    }

    @Test func vanGlidesBetweenPositionsAndLeavesWithTheOrder() async {
        let begin = Date.now
        let server = Answers(.success(snapshot(.onTheWay, van: DemoData.shop, at: begin)))
        let model = TrackingModel(code: code, server: server, findRoad: { _, _ in nil })
        await model.refresh()
        #expect(model.glide?.seconds == 0)
        await server.set(.success(snapshot(.onTheWay, van: DemoData.depot, at: begin.addingTimeInterval(12))))
        await model.refresh()
        #expect(model.glide?.path == RoadPath([DemoData.shop, DemoData.depot]))
        #expect(model.glide.map { abs($0.seconds - 12) < 0.01 } == true)
        await server.set(.success(snapshot(.delivered)))
        await model.refresh()
        #expect(model.glide == nil)
    }

    @Test func oldPositionIsNotShown() async {
        let old = Date.now.addingTimeInterval(-600)
        let model = TrackingModel(code: code, server: Answers(.success(snapshot(.next, van: DemoData.shop, at: old))))
        await model.refresh()
        #expect(model.glide == nil)
    }

    /// Seller and client on one phone: the client sees the van and gets the parcel, nobody touches the seller's screen.
    @Test(.timeLimit(.minutes(2))) func demoDayReachesTheClient() async throws {
        let container = try Storage.container(inMemory: true)
        DemoData.fill(container.mainContext)
        let settings = AppSettings(defaults: try #require(UserDefaults(suiteName: UUID().uuidString)))
        settings.usesLiveActivity = false
        let server = DemoTrackingServer(), courier = DemoCourier(server: server)
        let dispatcher = Dispatcher(
            context: container.mainContext, settings: settings, isDemo: true,
            publisher: TrackingPublisher(server: server), demoCourier: courier
        )
        try await dispatcher.buildRoute()
        dispatcher.start(float: .zero)
        let day = try #require(dispatcher.today)
        let order = try #require(day.ahead.compactMap(\.order).dropFirst().first)
        let code = try #require(order.trackingCode.flatMap { TrackingCode($0) })
        let model = TrackingModel(code: code, server: server)
        let following = Task { await model.follow() }
        defer { following.cancel() }
        courier.play(until: order)

        var seen: [TrackingStatus] = [], glides: Set<UUID> = []
        while seen.last != .delivered {
            if case .ready(let snapshot) = model.phase, snapshot.progress.status != seen.last { seen.append(snapshot.progress.status) }
            if let glide = model.glide { glides.insert(glide.id) }
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(seen == [.onTheWay, .next, .delivered])
        #expect(glides.count > 8)
        #expect(await eventuallyNil(model))
    }

    private func eventuallyNil(_ model: TrackingModel) async -> Bool {
        (try? await eventually { model.glide == nil }) ?? false
    }
}
