//
//  TrackingServer.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 28/12/26.
//

import Foundation

/// Everything that leaves the phone about one order. No name, no phone and no landmark of the client.
public struct TrackingUpdate: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var code: String
    public var status: TrackingStatus
    public var stopsBefore: Int?
    public var arrival: Date?
    public var amountDirams: Int
    public var payment: PaymentMethod?
    public var shopName: String
    public var shopPhone: String
    public var latitude: Double?
    public var longitude: Double?
    /// The server deletes the order this many days after the last change.
    public var keepDays: Int

    public init(
        id: UUID, code: TrackingCode, progress: TrackingProgress, amount: Money, payment: PaymentMethod?,
        shopName: String, shopPhone: String, point: Coordinate?, keepDays: Int
    ) {
        self.id = id
        self.code = code.text
        status = progress.status
        stopsBefore = progress.stopsBefore
        arrival = progress.arrival
        amountDirams = amount.dirams
        self.payment = payment
        self.shopName = String(shopName.prefix(60))
        self.shopPhone = String(shopPhone.prefix(32))
        latitude = point?.latitude
        longitude = point?.longitude
        self.keepDays = keepDays
    }

    enum CodingKeys: String, CodingKey {
        case id, status, latitude, longitude
        case code = "tracking_code"
        case stopsBefore = "stops_before"
        case arrival = "arrives_at"
        case amountDirams = "amount_dirams"
        case payment = "payment_method"
        case shopName = "shop_name"
        case shopPhone = "shop_phone"
        case keepDays = "keep_days"
    }

    /// Empty values are written as null: a missing key would leave the old value on the server.
    public func encode(to encoder: any Encoder) throws {
        var row = encoder.container(keyedBy: CodingKeys.self)
        try row.encode(id, forKey: .id)
        try row.encode(code, forKey: .code)
        try row.encode(status, forKey: .status)
        try row.encode(stopsBefore, forKey: .stopsBefore)
        try row.encode(arrival?.ISO8601Format(), forKey: .arrival)
        try row.encode(amountDirams, forKey: .amountDirams)
        try row.encode(payment, forKey: .payment)
        try row.encode(shopName, forKey: .shopName)
        try row.encode(shopPhone, forKey: .shopPhone)
        try row.encode(latitude, forKey: .latitude)
        try row.encode(longitude, forKey: .longitude)
        try row.encode(keepDays, forKey: .keepDays)
    }

    public init(from decoder: any Decoder) throws {
        let row = try decoder.container(keyedBy: CodingKeys.self)
        id = try row.decode(UUID.self, forKey: .id)
        code = try row.decode(String.self, forKey: .code)
        status = try row.decode(TrackingStatus.self, forKey: .status)
        stopsBefore = try row.decodeIfPresent(Int.self, forKey: .stopsBefore)
        arrival = try row.decodeIfPresent(String.self, forKey: .arrival).flatMap { try? Date($0, strategy: .iso8601) }
        amountDirams = try row.decode(Int.self, forKey: .amountDirams)
        payment = try row.decodeIfPresent(PaymentMethod.self, forKey: .payment)
        shopName = try row.decode(String.self, forKey: .shopName)
        shopPhone = try row.decode(String.self, forKey: .shopPhone)
        latitude = try row.decodeIfPresent(Double.self, forKey: .latitude)
        longitude = try row.decodeIfPresent(Double.self, forKey: .longitude)
        keepDays = try row.decode(Int.self, forKey: .keepDays)
    }
}

/// The only thing a client can read: one order.
public struct TrackingSnapshot: Equatable, Sendable {
    public struct Courier: Equatable, Sendable {
        public let point: Coordinate
        public let updatedAt: Date

        public init(point: Coordinate, updatedAt: Date) {
            self.point = point
            self.updatedAt = updatedAt
        }
    }

    public var progress: TrackingProgress
    public var amount: Money
    public var payment: PaymentMethod?
    public var shopName: String
    public var shopPhone: String
    public var destination: Coordinate?
    public var courier: Courier?
    public var updatedAt: Date

    init(
        progress: TrackingProgress, amount: Money, payment: PaymentMethod?, shopName: String, shopPhone: String,
        destination: Coordinate?, courier: Courier?, updatedAt: Date
    ) {
        self.progress = progress
        self.amount = amount
        self.payment = payment
        self.shopName = shopName
        self.shopPhone = shopPhone
        self.destination = destination
        self.courier = courier
        self.updatedAt = updatedAt
    }

    /// What the server would answer after this update. Used by the demo.
    public init(_ update: TrackingUpdate, courier: Courier?, updatedAt: Date) {
        self.init(
            progress: TrackingProgress(update.status, stopsBefore: update.stopsBefore, arrival: update.arrival),
            amount: Money(dirams: update.amountDirams), payment: update.payment,
            shopName: update.shopName, shopPhone: update.shopPhone,
            destination: Coordinate(longitude: update.longitude, latitude: update.latitude),
            courier: update.status.sharesPosition ? courier : nil, updatedAt: updatedAt
        )
    }
}

/// Answer of get_tracking. Times are seconds since 1970, so no date format can break them.
public struct TrackingReply: Decodable, Sendable {
    private struct Order: Decodable {
        let status: TrackingStatus
        let stops_before: Int?
        let arrives_at: Double?
        let amount_dirams: Int
        let payment_method: PaymentMethod?
        let shop_name, shop_phone: String
        let latitude, longitude: Double?
        let updated_at: Double
    }

    private struct Position: Decodable {
        let latitude, longitude, updated_at: Double
    }

    private enum Key: String, CodingKey { case state, order, position }

    public let result: Result<TrackingSnapshot, TrackingError>

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: Key.self)
        switch try values.decode(String.self, forKey: .state) {
        case "expired": result = .failure(.expired)
        case "unknown": result = .failure(.unknownCode)
        default:
            let order = try values.decode(Order.self, forKey: .order)
            let position = try values.decodeIfPresent(Position.self, forKey: .position)
            result = .success(TrackingSnapshot(
                progress: TrackingProgress(
                    order.status, stopsBefore: order.stops_before, arrival: order.arrives_at.map(Date.init(timeIntervalSince1970:))
                ),
                amount: Money(dirams: order.amount_dirams), payment: order.payment_method,
                shopName: order.shop_name, shopPhone: order.shop_phone,
                destination: Coordinate(longitude: order.longitude, latitude: order.latitude),
                courier: position.flatMap { position in
                    Coordinate(longitude: position.longitude, latitude: position.latitude)
                        .map { .init(point: $0, updatedAt: Date(timeIntervalSince1970: position.updated_at)) }
                },
                updatedAt: Date(timeIntervalSince1970: order.updated_at)
            ))
        }
    }
}

public enum TrackingError: Error, Equatable, Sendable {
    case unknownCode, expired, offline
    /// The server understood the request and said no. Sending the same again will not help.
    case rejected
    /// Broken on the server side, worth another try.
    case unavailable
    /// The server is there, but the project on it is not finished.
    case anonymousSignInIsOff, tablesAreMissing
}

/// The seller writes, the client reads. The app has two versions: a real server and one in memory for the demo.
public protocol TrackingServer: Sendable {
    func publish(_ updates: [TrackingUpdate]) async throws
    func remove(_ ids: [UUID]) async throws
    func removeEverything() async throws
    /// The server gives the position only to the orders that are on the way.
    func report(_ position: Coordinate) async throws

    func tracking(_ code: TrackingCode) async throws -> TrackingSnapshot
    /// Says that something has changed, never what. Ends when the connection is lost.
    func changes(_ code: TrackingCode) async -> AsyncStream<Void>
}
