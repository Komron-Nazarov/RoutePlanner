//
//  Models.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import Foundation
import RasonCore
import SwiftData

@Model
final class Shipment {
    var id: UUID = UUID()
    var origin: String = ""
    var weight: Double = 0
    var feeDirams: Int = 0
    var expectedAt: Date = Date()
    var hasArrived: Bool = false
    var receivedAt: Date?
    var depotName: String = ""
    var depotLongitude: Double?
    var depotLatitude: Double?
    @Relationship(deleteRule: .nullify, inverse: \ShopOrder.shipment) var orders: [ShopOrder] = []
    @Relationship(deleteRule: .nullify, inverse: \MoneyRecord.shipment) var records: [MoneyRecord] = []

    init(origin: String, weight: Double, fee: Money, expectedAt: Date, depotName: String, depot: Coordinate?) {
        self.origin = origin
        self.weight = weight
        feeDirams = fee.dirams
        self.expectedAt = expectedAt
        self.depotName = depotName
        self.depot = depot
    }

    var fee: Money {
        get { Money(dirams: feeDirams) }
        set { feeDirams = newValue.dirams }
    }

    var depot: Coordinate? {
        get { Coordinate(longitude: depotLongitude, latitude: depotLatitude) }
        set { (depotLongitude, depotLatitude) = (newValue?.longitude, newValue?.latitude) }
    }

    var isFeePaid: Bool { records.contains { $0.kind == .cargoFee } }
    var sortedOrders: [ShopOrder] { orders.sorted { $0.createdAt < $1.createdAt } }
    var waitingAtDepot: [ShopOrder] {
        sortedOrders.filter { $0.availability == .atDepot && $0.delivery == .waiting }
    }
}

@Model
final class ShopOrder {
    var id: UUID = UUID()
    var client: String = ""
    var phone: String = ""
    var landmark: String = ""
    var longitude: Double?
    var latitude: Double?
    var amountDirams: Int = 0
    var createdAt: Date = Date()
    var closedAt: Date?
    var availabilityRaw: String = Availability.onHand.rawValue
    var deliveryRaw: String = DeliveryState.waiting.rawValue
    var shipment: Shipment?
    @Relationship(deleteRule: .nullify, inverse: \MoneyRecord.order) var records: [MoneyRecord] = []
    @Relationship(deleteRule: .cascade, inverse: \RouteStop.order) var stops: [RouteStop] = []

    init(client: String, phone: String, landmark: String, point: Coordinate?, amount: Money, shipment: Shipment? = nil) {
        self.client = client
        self.phone = phone
        self.landmark = landmark
        amountDirams = amount.dirams
        self.shipment = shipment
        self.point = point
        if shipment != nil { availability = .inTransit }
    }

    var amount: Money {
        get { Money(dirams: amountDirams) }
        set { amountDirams = newValue.dirams }
    }

    var point: Coordinate? {
        get { Coordinate(longitude: longitude, latitude: latitude) }
        set { (longitude, latitude) = (newValue?.longitude, newValue?.latitude) }
    }

    var availability: Availability {
        get { Availability(rawValue: availabilityRaw) ?? .onHand }
        set { availabilityRaw = newValue.rawValue }
    }

    var delivery: DeliveryState {
        get { DeliveryState(rawValue: deliveryRaw) ?? .waiting }
        set { deliveryRaw = newValue.rawValue }
    }

    var isReady: Bool { Readiness.canGoOnRoute(availability, delivery, hasPoint: point != nil) }
    var displayName: String { client.isEmpty ? "Без имени" : client }

    /// The payment is never stored on the order itself, so it cannot disagree with the day total.
    var paymentMethod: PaymentMethod? {
        records.filter { $0.kind == .payment }.max { $0.createdAt < $1.createdAt }?.method
    }
}

@Model
final class WorkDay {
    var id: UUID = UUID()
    var createdAt: Date = Date()
    var startedAt: Date?
    var closedAt: Date?
    var floatDirams: Int = 0
    var countedDirams: Int?
    var metresBefore: Double = 0
    var metresAfter: Double = 0
    var courierLongitude: Double?
    var courierLatitude: Double?
    var isAtStop: Bool = false
    @Relationship(deleteRule: .cascade, inverse: \RouteStop.day) var stops: [RouteStop] = []
    @Relationship(deleteRule: .cascade, inverse: \MoneyRecord.day) var records: [MoneyRecord] = []

    init(float: Money = .zero) {
        floatDirams = float.dirams
    }

    var float: Money {
        get { Money(dirams: floatDirams) }
        set { floatDirams = newValue.dirams }
    }

    var counted: Money? {
        get { countedDirams.map(Money.init(dirams:)) }
        set { countedDirams = newValue?.dirams }
    }

    var courier: Coordinate? {
        get { Coordinate(longitude: courierLongitude, latitude: courierLatitude) }
        set { (courierLongitude, courierLatitude) = (newValue?.longitude, newValue?.latitude) }
    }

    var route: [RouteStop] { stops.sorted { $0.position < $1.position } }
    var ahead: [RouteStop] { route.filter { $0.finishedAt == nil } }
    var nextStop: RouteStop? { ahead.first }
    var isDriving: Bool { startedAt != nil && closedAt == nil && nextStop != nil }

    var total: DayTotal {
        DayTotal(
            float: float,
            entries: records.map { CashEntry($0.kind, $0.method, $0.amount) },
            counted: counted
        )
    }

    /// Boxes in the van: loaded and not handed over yet. A refused one comes back to the shop.
    var boxesInVan: Int {
        stops.filter { stop in
            guard stop.kind == .delivery, let order = stop.order else { return false }
            return order.availability == .onHand && order.delivery != .delivered
        }.count
    }
}

@Model
final class RouteStop {
    var id: UUID = UUID()
    var kindRaw: String = StopKind.delivery.rawValue
    var position: Int = 0
    var longitude: Double = 0
    var latitude: Double = 0
    var finishedAt: Date?
    var day: WorkDay?
    var order: ShopOrder?
    var shipment: Shipment?

    init(kind: StopKind, position: Int, coordinate: Coordinate, order: ShopOrder? = nil, shipment: Shipment? = nil) {
        kindRaw = kind.rawValue
        self.position = position
        longitude = coordinate.longitude
        latitude = coordinate.latitude
        self.order = order
        self.shipment = shipment
    }

    var kind: StopKind { StopKind(rawValue: kindRaw) ?? .delivery }
    var coordinate: Coordinate { Coordinate(longitude: longitude, latitude: latitude) }

    var title: String {
        switch kind {
        case .pickup: shipment.map { $0.depotName.isEmpty ? "Пункт карго" : $0.depotName } ?? "Пункт карго"
        case .delivery: order.map { $0.landmark.isEmpty ? $0.displayName : $0.landmark } ?? "Заказ удалён"
        case .dropOff: "Магазин"
        }
    }
}

@Model
final class MoneyRecord {
    var id: UUID = UUID()
    var kindRaw: String = EntryKind.payment.rawValue
    var methodRaw: String = PaymentMethod.cash.rawValue
    var amountDirams: Int = 0
    var createdAt: Date = Date()
    var day: WorkDay?
    var order: ShopOrder?
    var shipment: Shipment?

    init(_ kind: EntryKind, _ method: PaymentMethod, _ amount: Money, order: ShopOrder? = nil, shipment: Shipment? = nil) {
        kindRaw = kind.rawValue
        methodRaw = method.rawValue
        amountDirams = amount.dirams
        self.order = order
        self.shipment = shipment
    }

    var kind: EntryKind { EntryKind(rawValue: kindRaw) ?? .payment }
    var method: PaymentMethod { PaymentMethod(rawValue: methodRaw) ?? .cash }
    var amount: Money { Money(dirams: amountDirams) }
}

enum Storage {
    static let schema = Schema([Shipment.self, ShopOrder.self, WorkDay.self, RouteStop.self, MoneyRecord.self])

    static func container(inMemory: Bool) throws -> ModelContainer {
        try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory))
    }

    /// Deleted rows can stay readable inside the database files, so the files go too.
    static func removeFiles(at url: URL = ModelConfiguration(schema: schema).url) {
        for suffix in ["", "-wal", "-shm"] {
            try? FileManager.default.removeItem(atPath: url.path(percentEncoded: false) + suffix)
        }
    }
}

private extension Coordinate {
    init?(longitude: Double?, latitude: Double?) {
        guard let longitude, let latitude else { return nil }
        self.init(longitude: longitude, latitude: latitude)
    }
}
