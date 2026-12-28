//
//  TrackingStatus.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 28/12/26.
//

import Foundation

/// What the client sees about the order.
public enum TrackingStatus: String, Codable, CaseIterable, Sendable {
    case accepted, pickedUp = "picked_up", onTheWay = "on_the_way", next, delivered, refused, postponed

    /// The straight way of an order. Refused and postponed are outside of it.
    public static let steps: [TrackingStatus] = [.accepted, .pickedUp, .onTheWay, .next, .delivered]

    /// Only these two let the client see where the van is.
    public var sharesPosition: Bool { self == .onTheWay || self == .next }
    public var isClosed: Bool { self == .delivered || self == .refused }
}

public struct TrackingProgress: Equatable, Sendable {
    public let status: TrackingStatus
    public let stopsBefore: Int?
    /// Empty for the next client means that the courier is already at the door.
    public let arrival: Date?

    public init(_ status: TrackingStatus, stopsBefore: Int? = nil, arrival: Date? = nil) {
        self.status = status
        self.stopsBefore = stopsBefore
        self.arrival = arrival
    }
}

/// Turns the stops that are left into what every client may know: a status, a place in the queue and a time.
public struct TrackingQueue: Sendable {
    public struct Stop: Equatable, Sendable {
        public let id: UUID
        /// Empty for the depot and the shop.
        public let orderID: UUID?
        public let isPostponed: Bool

        public init(id: UUID, orderID: UUID?, isPostponed: Bool = false) {
            self.id = id
            self.orderID = orderID
            self.isPostponed = isPostponed
        }
    }

    public struct Order: Equatable, Sendable {
        public let id: UUID
        public let availability: Availability
        public let delivery: DeliveryState
        /// Was on a route of a closed day and did not get to the client.
        public let isCarriedOver: Bool

        public init(id: UUID, availability: Availability, delivery: DeliveryState, isCarriedOver: Bool = false) {
            self.id = id
            self.availability = availability
            self.delivery = delivery
            self.isCarriedOver = isCarriedOver
        }
    }

    private let ahead: [Stop]
    private let isDriving: Bool
    private let arrivals: [UUID: Date]

    public init(ahead: [Stop], isDriving: Bool, arrivals: [UUID: Date]) {
        self.ahead = ahead
        self.isDriving = isDriving
        self.arrivals = arrivals
    }

    public func progress(of order: Order) -> TrackingProgress {
        switch order.delivery {
        case .delivered, .returned: return TrackingProgress(.delivered)
        case .refused: return TrackingProgress(.refused)
        case .waiting: break
        }
        guard order.availability != .missing, order.availability != .damaged else { return TrackingProgress(.postponed) }
        let waiting: TrackingStatus = order.availability == .onHand ? .pickedUp : .accepted
        guard let index = ahead.firstIndex(where: { $0.orderID == order.id }) else {
            return TrackingProgress(order.isCarriedOver ? .postponed : waiting)
        }
        guard isDriving else { return TrackingProgress(waiting) }
        let stop = ahead[index]
        let status: TrackingStatus = if index == 0 {
            .next
        } else if stop.isPostponed {
            .postponed
        } else {
            order.availability == .onHand ? .onTheWay : .accepted
        }
        return TrackingProgress(status, stopsBefore: index, arrival: arrivals[stop.id].map { Schedule.rounded($0) })
    }
}
