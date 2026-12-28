//
//  ClientData.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import Foundation
import RasonCore
import SwiftData

/// Export and removal of everything the app stores about clients.
@MainActor
enum ClientData {
    private struct Export: Encodable {
        struct Order: Encodable {
            let client, phone, landmark, availability, delivery: String
            let longitude, latitude: Double?
            let somoni: Double
            let createdAt: Date
            let closedAt: Date?
            let payment: String?
        }
        struct Shipment: Encodable {
            let origin, depot: String
            let kilograms, fee: Double
            let expectedAt: Date
        }
        struct Day: Encodable {
            let date: Date
            let float, expected, ownMoney: Double
            let counted: Double?
        }

        let exportedAt: Date
        let orders: [Order]
        let shipments: [Shipment]
        let days: [Day]
    }

    static func exportFile(from context: ModelContext) throws -> URL {
        func somoni(_ money: Money) -> Double { Double(money.dirams) / 100 }
        let export = Export(
            exportedAt: .now,
            orders: try context.fetch(FetchDescriptor<ShopOrder>(sortBy: [SortDescriptor(\.createdAt)])).map {
                .init(
                    client: $0.client, phone: $0.phone, landmark: $0.landmark,
                    availability: $0.availabilityRaw, delivery: $0.deliveryRaw,
                    longitude: $0.longitude, latitude: $0.latitude, somoni: somoni($0.amount),
                    createdAt: $0.createdAt, closedAt: $0.closedAt, payment: $0.paymentMethod?.rawValue
                )
            },
            shipments: try context.fetch(FetchDescriptor<Shipment>()).map {
                .init(origin: $0.origin, depot: $0.depotName, kilograms: $0.weight, fee: somoni($0.fee), expectedAt: $0.expectedAt)
            },
            days: try context.fetch(FetchDescriptor<WorkDay>(sortBy: [SortDescriptor(\.createdAt)])).map {
                let total = $0.total
                return .init(
                    date: $0.createdAt, float: somoni(total.float), expected: somoni(total.expected),
                    ownMoney: somoni(total.ownMoney), counted: total.counted.map(somoni)
                )
            }
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let url = URL.temporaryDirectory.appending(path: "orders-export.json")
        try encoder.encode(export).write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }

    static func deleteEverything(in context: ModelContext) throws {
        for record in try context.fetch(FetchDescriptor<MoneyRecord>()) { context.delete(record) }
        for stop in try context.fetch(FetchDescriptor<RouteStop>()) { context.delete(stop) }
        for day in try context.fetch(FetchDescriptor<WorkDay>()) { context.delete(day) }
        for order in try context.fetch(FetchDescriptor<ShopOrder>()) { context.delete(order) }
        for shipment in try context.fetch(FetchDescriptor<Shipment>()) { context.delete(shipment) }
        try context.save()
        try? FileManager.default.removeItem(at: URL.temporaryDirectory.appending(path: "orders-export.json"))
    }

    /// Keeps the sums for the totals, removes who and where.
    static func forgetClients(closedBefore date: Date, in context: ModelContext) throws {
        let orders = try context.fetch(FetchDescriptor<ShopOrder>())
        for order in orders {
            guard let closedAt = order.closedAt, closedAt < date else { continue }
            forget(order)
        }
        try context.save()
    }

    static func forget(_ order: ShopOrder) {
        order.client = ""
        order.phone = ""
        order.landmark = ""
        guard order.delivery != .waiting else { return }
        order.point = nil
        for stop in order.stops where stop.day?.closedAt != nil {
            stop.longitude = 0
            stop.latitude = 0
        }
    }
}
