//
//  Dispatcher.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import Foundation
import Observation
import RasonCore
import SwiftData

/// Everything that changes orders, the route and the money goes through here.
@MainActor
@Observable
final class Dispatcher {
    enum Failure: LocalizedError {
        case noShop, nothingReady, noRoad

        var errorDescription: String? {
            switch self {
            case .noShop: "Сначала поставь точку магазина в настройках."
            case .nothingReady: "Нет готовых заказов с точкой на карте."
            case .noRoad: "Не получилось найти дорогу до одной из точек. Проверь, что она в Душанбе."
            }
        }
    }

    /// Boxes flying from the depot into the van, or from the van to a house.
    struct Toss: Equatable {
        let id = UUID()
        let count: Int
        let point: Coordinate
        let isLoading: Bool
    }

    let context: ModelContext
    /// Keeps the store open while an action still runs, even if the session is already closed.
    private let container: ModelContainer
    let settings: AppSettings
    let isDemo: Bool
    let publisher: TrackingPublisher?
    /// Drives the van by itself in the demo.
    let demoCourier: DemoCourier?

    private(set) var legs: [RoadPath] = []
    /// The road next to the courier, where the van stands.
    private(set) var courierOnRoad: Coordinate?
    private(set) var isPlanning = false
    private(set) var toss: Toss?
    /// Changes with every new leg, so the map knows when to start the van again.
    private(set) var legID = UUID()
    private var undo: (() -> Void)?

    var canUndo: Bool { undo != nil }

    init(
        context: ModelContext, settings: AppSettings, isDemo: Bool,
        publisher: TrackingPublisher? = nil, demoCourier: DemoCourier? = nil
    ) {
        self.publisher = publisher
        self.demoCourier = demoCourier
        self.context = context
        container = context.container
        self.settings = settings
        self.isDemo = isDemo
    }

    var shop: Coordinate? { isDemo ? DemoData.shop : settings.shop }

    var today: WorkDay? {
        var request = FetchDescriptor<WorkDay>(
            predicate: #Predicate { $0.closedAt == nil },
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        request.fetchLimit = 1
        return try? context.fetch(request).first
    }

    // MARK: Receiving

    func receive(_ shipment: Shipment, marks: [UUID: ReceiptMark]) {
        for order in shipment.orders where order.availability != .onHand {
            order.availability = (marks[order.id] ?? .arrived).availability
        }
        shipment.hasArrived = true
        shipment.receivedAt = .now
        dropDraftRoute()
        save()
        announce()
    }

    // MARK: Route

    func buildRoute() async throws {
        guard let shop else { throw Failure.noShop }
        let orders = try context.fetch(FetchDescriptor<ShopOrder>(sortBy: [SortDescriptor(\.createdAt)])).filter(\.isReady)
        guard !orders.isEmpty else { throw Failure.nothingReady }
        isPlanning = true
        defer { isPlanning = false }

        let depots = shipmentsToVisit(orders)
        let plan: RoutePlan
        do {
            plan = try await RoadStore.shared.plan(from: shop, tasks: tasks(orders, depots: depots), finish: shop)
        } catch {
            throw Failure.noRoad
        }

        let day = today ?? newDay()
        for stop in day.stops { context.delete(stop) }
        day.stops = []
        let byID = Dictionary(uniqueKeysWithValues: orders.map { ($0.id, $0) })
        for (index, id) in plan.order.enumerated() {
            if let order = byID[id], let point = order.point {
                add(RouteStop(kind: .delivery, position: index, coordinate: point, order: order), to: day)
            } else if let shipment = depots.first(where: { $0.id == id }), let depot = shipment.depot {
                add(RouteStop(kind: .pickup, position: index, coordinate: depot, shipment: shipment), to: day)
            }
        }
        add(RouteStop(kind: .dropOff, position: plan.order.count, coordinate: shop), to: day)
        day.metresBefore = plan.before
        day.metresAfter = plan.after
        day.courier = shop
        day.isAtStop = false
        undo = nil
        save()
        await refreshLegs()
        announce()
    }

    func cancelDraft() {
        dropDraftRoute()
        save()
        legs = []
        announce()
    }

    func start(float: Money) {
        guard let day = today, day.nextStop != nil else { return }
        day.float = float
        day.startedAt = .now
        save()
        legID = UUID()
        announce()
    }

    func arrive() {
        guard let day = today, day.isDriving, !day.isAtStop, let stop = day.nextStop else { return }
        day.isAtStop = true
        day.courier = stop.coordinate
        if !legs.isEmpty { courierOnRoad = legs.removeFirst().points.last }
        save()
        announce()
    }

    // MARK: At the stop

    /// The goods are checked once more at the depot. What is not there leaves the route.
    func pickUp(marks: [UUID: ReceiptMark], paid: Money, method: PaymentMethod) async {
        guard let day = today, let stop = day.nextStop, stop.kind == .pickup, let shipment = stop.shipment else { return }
        let orders = shipment.waitingAtDepot
        let before = orders.map { ($0, $0.availability) }
        var taken = 0
        for order in orders {
            let mark = marks[order.id] ?? .arrived
            order.availability = mark == .arrived ? .onHand : mark.availability
            if mark == .arrived { taken += 1 }
        }
        var record: MoneyRecord?
        if paid > .zero { record = addRecord(MoneyRecord(.cargoFee, method, paid, shipment: shipment), to: day) }
        let removed = day.ahead.filter { $0.kind == .delivery && $0.order?.availability.isReady == false }
        let removedOrders = removed.compactMap(\.order)
        for item in removed { context.delete(item) }
        day.stops.removeAll { item in removed.contains { $0 === item } }

        finish(stop, in: day) { [weak self] in
            for (order, availability) in before { order.availability = availability }
            if let record { self?.context.delete(record) }
            for order in removedOrders {
                guard let point = order.point else { continue }
                self?.add(RouteStop(kind: .delivery, position: 0, coordinate: point, order: order), to: day)
            }
            self?.putFirst(stop, in: day)
        }
        toss = Toss(count: taken, point: stop.coordinate, isLoading: true)
        if !removed.isEmpty { await replanAhead() }
        await nextLeg()
    }

    func deliver(paidBy method: PaymentMethod) async {
        guard let day = today, let stop = day.nextStop, let order = stop.order else { return }
        let undoOrder = close(order, as: .delivered, method: method)
        finish(stop, in: day, undo: undoOrder)
        toss = Toss(count: 1, point: stop.coordinate, isLoading: false)
        await nextLeg()
    }

    func refuse() async {
        guard let day = today, let stop = day.nextStop, let order = stop.order else { return }
        let undoOrder = close(order, as: .refused, method: nil)
        finish(stop, in: day, undo: undoOrder)
        await nextLeg()
    }

    /// The client is not at home: the stop goes to the end and the rest is planned again from here.
    func postpone() async {
        guard let day = today, let stop = day.nextStop, stop.kind == .delivery else { return }
        let deliveries = day.ahead.filter { $0.kind != .dropOff }
        guard deliveries.count > 1, let finish = day.ahead.last else { return }
        let positions = day.stops.map { ($0, $0.position) }
        let courier = day.courier, wasAtStop = day.isAtStop, wasPostponed = stop.isPostponed
        day.isAtStop = false
        stop.isPostponed = true
        stop.position = finish.position
        finish.position += 1
        await replanAhead(keepLast: stop)
        undo = { [weak self] in
            for (item, position) in positions { item.position = position }
            day.courier = courier
            day.isAtStop = wasAtStop
            stop.isPostponed = wasPostponed
            self?.save()
        }
        await nextLeg()
    }

    func undoLast() async {
        guard let undo else { return }
        undo()
        self.undo = nil
        toss = nil
        save()
        await refreshLegs()
        announce()
    }

    // MARK: Orders

    /// Delivery outside of a route, for days with one or two orders.
    func deliverNow(_ order: ShopOrder, paidBy method: PaymentMethod) async {
        if let day = today, day.isDriving, day.nextStop?.order === order {
            arrive()
            return await deliver(paidBy: method)
        }
        _ = close(order, as: .delivered, method: method)
        if order.availability == .atDepot { order.availability = .onHand }
        await leaveRoute(order)
    }

    func refuseNow(_ order: ShopOrder) async {
        if let day = today, day.isDriving, day.nextStop?.order === order {
            arrive()
            return await refuse()
        }
        _ = close(order, as: .refused, method: nil)
        await leaveRoute(order)
    }

    func refund(_ order: ShopOrder, by method: PaymentMethod) {
        guard order.delivery == .delivered else { return }
        order.delivery = .returned
        addRecord(MoneyRecord(.refund, method, order.amount, order: order), to: today ?? newDay())
        undo = nil
        save()
        announce()
    }

    func reopen(_ order: ShopOrder) {
        guard order.delivery == .refused else { return }
        order.delivery = .waiting
        order.closedAt = nil
        undo = nil
        save()
        announce()
    }

    func add(_ order: ShopOrder, to shipment: Shipment?) async {
        context.insert(order)
        order.shipment = shipment
        order.availability = shipment == nil ? .onHand : .inTransit
        if let day = today {
            if day.isDriving, order.isReady, let point = order.point, let last = day.ahead.last {
                add(RouteStop(kind: .delivery, position: last.position, coordinate: point, order: order), to: day)
                last.position += 1
                undo = nil
                if day.nextStop?.order === order { day.isAtStop = false }
                await replanAhead(keepFirst: day.isAtStop || day.ahead.count > 2)
                await refreshLegs()
                legID = UUID()
            } else if day.startedAt == nil {
                dropDraftRoute()
            }
        }
        save()
        announce()
    }

    func delete(_ order: ShopOrder) async {
        let wasNext = today?.nextStop?.order === order
        publisher?.remove(order.id)
        for stop in order.stops { context.delete(stop) }
        today?.stops.removeAll { $0.order === order }
        context.delete(order)
        undo = nil
        if wasNext { today?.isAtStop = false }
        if today?.startedAt == nil { dropDraftRoute() }
        save()
        await refreshLegs()
        if wasNext { legID = UUID() }
        announce()
    }

    func delete(_ shipment: Shipment) async {
        for order in shipment.orders where order.availability == .inTransit || order.availability == .atDepot {
            order.availability = .missing
        }
        for stop in today?.stops.filter({ $0.shipment === shipment }) ?? [] { context.delete(stop) }
        today?.stops.removeAll { $0.shipment === shipment }
        if today?.startedAt == nil { dropDraftRoute() }
        context.delete(shipment)
        undo = nil
        save()
        await refreshLegs()
        announce()
    }

    // MARK: Day

    func closeDay(counted: Money) {
        guard let day = today else { return }
        day.counted = counted
        day.closedAt = .now
        for stop in day.ahead where stop.kind == .dropOff { stop.finishedAt = .now }
        undo = nil
        toss = nil
        legs = []
        save()
        announce()
    }

    func refreshLegs() async {
        guard let day = today, let courier = day.courier else {
            legs = []
            return
        }
        let stops = day.isAtStop ? Array(day.ahead.dropFirst()) : day.ahead
        legs = await RoadStore.shared.legs([courier] + stops.map(\.coordinate))
        if let start = legs.first?.points.first {
            courierOnRoad = start
        } else {
            courierOnRoad = await RoadStore.shared.road(near: courier)
        }
    }

    /// Arrival times for the stops ahead. At a stop the first one is already here.
    func arrivals(from now: Date = .now) -> [UUID: Date] {
        guard let day = today else { return [:] }
        let stops = day.isAtStop ? Array(day.ahead.dropFirst()) : day.ahead
        let start = day.isAtStop ? now.addingTimeInterval(settings.schedule.minutesPerStop * 60) : now
        let times = settings.schedule.arrivals(legs: legs.map(\.length), from: start)
        return Dictionary(zip(stops.map(\.id), times), uniquingKeysWith: { first, _ in first })
    }

    /// Tells everyone outside of the app: the lock screen and the clients.
    func announce() {
        updateActivity()
        publishTracking()
        demoCourier?.update(self)
    }

    func updateActivity() {
        guard let day = today, day.isDriving, settings.usesLiveActivity, let stop = day.nextStop,
              let index = day.route.firstIndex(where: { $0 === stop }) else {
            CourierActivity.end()
            return
        }
        CourierActivity.show(.init(
            kind: .init(rawValue: stop.kind.rawValue) ?? .delivery,
            number: index + 1,
            total: day.route.count,
            title: stop.title,
            sum: sum(at: stop, in: day).text,
            arrival: Schedule.rounded(arrivals()[stop.id] ?? .now),
            hasArrived: day.isAtStop
        ))
    }

    func sum(at stop: RouteStop, in day: WorkDay) -> Money {
        switch stop.kind {
        case .pickup: stop.shipment.map { $0.isFeePaid ? .zero : -$0.fee } ?? .zero
        case .delivery: stop.order?.amount ?? .zero
        case .dropOff: day.total.expected
        }
    }

    // MARK: Tracking

    /// Sends what has changed for every order with a code. The same state is never sent twice.
    func publishTracking(now: Date = .now) {
        guard let publisher, publisher.isOn else { return }
        let day = today, isDriving = day?.isDriving ?? false
        // On the route the order gets its code. Also when the route is older than the keys.
        let newcomers = (day?.ahead ?? []).compactMap(\.order).filter { $0.trackingCode == nil }
        for order in newcomers { order.trackingCode = TrackingCode.random().text }
        if !newcomers.isEmpty { save() }
        let request = FetchDescriptor<ShopOrder>(predicate: #Predicate { $0.trackingCode != nil })
        let queue = TrackingQueue(
            ahead: (day?.ahead ?? []).map { .init(id: $0.id, orderID: $0.order?.id, isPostponed: $0.isPostponed) },
            isDriving: isDriving, arrivals: isDriving ? arrivals(from: now) : [:]
        )
        let limit = now.addingTimeInterval(-Double(settings.trackingDays) * 86_400)
        var updates: [TrackingUpdate] = []
        for order in (try? context.fetch(request)) ?? [] {
            if let closedAt = order.closedAt, closedAt < limit {
                publisher.forget(order.id)
                continue
            }
            guard let code = order.trackingCode.flatMap({ TrackingCode($0) }) else { continue }
            updates.append(TrackingUpdate(
                id: order.id, code: code,
                progress: queue.progress(of: .init(
                    id: order.id, availability: order.availability, delivery: order.delivery,
                    isCarriedOver: order.stops.contains { $0.finishedAt == nil && $0.day?.closedAt != nil }
                )),
                amount: order.amount, payment: order.paymentMethod,
                shopName: isDemo ? DemoData.shopName : settings.shopName,
                shopPhone: isDemo ? DemoData.shopPhone : settings.shopPhone,
                point: order.point, keepDays: settings.trackingDays
            ))
        }
        publisher.publish(updates)
        if !isDemo {
            publisher.followCourier(settings.sharesLocation && updates.contains { $0.status.sharesPosition })
        }
    }

    // MARK: Helpers

    private func shipmentsToVisit(_ orders: [ShopOrder]) -> [Shipment] {
        var seen = Set<UUID>()
        return orders.filter { $0.availability == .atDepot }.compactMap(\.shipment)
            .filter { $0.depot != nil && seen.insert($0.id).inserted }
    }

    private func tasks(_ orders: [ShopOrder], depots: [Shipment]) -> [RouteTask] {
        let pickups = depots.compactMap { shipment in
            shipment.depot.map { RouteTask(id: shipment.id, kind: .pickup, coordinate: $0) }
        }
        let deliveries = orders.compactMap { order in
            order.point.map {
                RouteTask(
                    id: order.id, kind: .delivery, coordinate: $0,
                    pickupID: order.availability == .atDepot ? order.shipment?.id : nil
                )
            }
        }
        return pickups + deliveries
    }

    /// Plans only what is left. Finished stops keep their places.
    private func replanAhead(keepFirst: Bool = false, keepLast: RouteStop? = nil) async {
        guard let day = today, let courier = day.courier, let finish = day.ahead.last else { return }
        var open = day.ahead.dropLast().filter { $0 !== keepLast }
        let first = keepFirst && !open.isEmpty ? open.removeFirst() : nil
        guard open.count > 1 else {
            renumber(day, ahead: [first].compactMap { $0 } + open + [keepLast].compactMap { $0 } + [finish])
            return
        }
        let tasks = open.map { stop in
            let shipment = stop.order?.availability == .atDepot ? stop.order?.shipment : nil
            let pickup = open.first { $0.kind == .pickup && $0.shipment === shipment && shipment != nil }
            return RouteTask(id: stop.id, kind: stop.kind, coordinate: stop.coordinate, pickupID: pickup?.id)
        }
        let start = first?.coordinate ?? courier
        guard let plan = try? await RoadStore.shared.plan(from: start, tasks: tasks, finish: (keepLast ?? finish).coordinate) else { return }
        let byID = Dictionary(uniqueKeysWithValues: open.map { ($0.id, $0) })
        renumber(day, ahead: [first].compactMap { $0 } + plan.order.compactMap { byID[$0] } + [keepLast].compactMap { $0 } + [finish])
    }

    private func renumber(_ day: WorkDay, ahead: [RouteStop]) {
        let done = day.route.filter { $0.finishedAt != nil }
        for (index, stop) in (done + ahead).enumerated() { stop.position = index }
        save()
    }

    private func putFirst(_ stop: RouteStop, in day: WorkDay) {
        let rest = day.ahead.filter { $0 !== stop }
        renumber(day, ahead: [stop] + rest.filter { $0.kind != .dropOff } + rest.filter { $0.kind == .dropOff })
    }

    private func finish(_ stop: RouteStop, in day: WorkDay, undo undoChanges: @escaping () -> Void) {
        let courier = day.courier
        stop.finishedAt = .now
        day.courier = stop.coordinate
        day.isAtStop = false
        undo = { [weak self] in
            stop.finishedAt = nil
            day.courier = courier
            day.isAtStop = true
            undoChanges()
            self?.save()
        }
        save()
    }

    private func close(_ order: ShopOrder, as state: DeliveryState, method: PaymentMethod?) -> () -> Void {
        let availability = order.availability
        order.delivery = state
        order.closedAt = .now
        var record: MoneyRecord?
        if let method, order.amount > .zero {
            record = addRecord(MoneyRecord(.payment, method, order.amount, order: order), to: today ?? newDay())
        }
        return { [weak self] in
            order.delivery = .waiting
            order.availability = availability
            order.closedAt = nil
            if let record { self?.context.delete(record) }
        }
    }

    private func leaveRoute(_ order: ShopOrder) async {
        undo = nil
        if let day = today {
            if day.startedAt == nil {
                dropDraftRoute()
            } else {
                for stop in day.ahead where stop.order === order { stop.finishedAt = .now }
                renumber(day, ahead: day.ahead)
            }
        }
        save()
        await refreshLegs()
        announce()
    }

    private func nextLeg() async {
        save()
        await refreshLegs()
        legID = UUID()
        announce()
    }

    private func newDay() -> WorkDay {
        let day = WorkDay()
        context.insert(day)
        return day
    }

    private func dropDraftRoute() {
        guard let day = today, day.startedAt == nil else { return }
        for stop in day.stops { context.delete(stop) }
        day.stops = []
        if day.records.isEmpty { context.delete(day) }
        legs = []
    }

    private func add(_ stop: RouteStop, to day: WorkDay) {
        context.insert(stop)
        stop.day = day
    }

    @discardableResult
    private func addRecord(_ record: MoneyRecord, to day: WorkDay) -> MoneyRecord {
        context.insert(record)
        record.day = day
        return record
    }

    private func save() {
        do {
            try context.save()
        } catch {
            assertionFailure("Could not save: \(error)")
        }
    }
}
