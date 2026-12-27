//
//  OrderState.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

public enum Availability: String, Codable, CaseIterable, Sendable {
    case inTransit, atDepot, onHand, missing, damaged

    /// Only goods that exist and are intact may go on a route.
    public var isReady: Bool { self == .atDepot || self == .onHand }
}

public enum DeliveryState: String, Codable, CaseIterable, Sendable {
    case waiting, delivered, refused, returned
}

public enum ReceiptMark: String, Codable, CaseIterable, Sendable {
    case arrived, damaged, missing

    public var availability: Availability {
        switch self {
        case .arrived: .atDepot
        case .damaged: .damaged
        case .missing: .missing
        }
    }

    public init?(_ availability: Availability) {
        switch availability {
        case .atDepot, .onHand: self = .arrived
        case .damaged: self = .damaged
        case .missing: self = .missing
        case .inTransit: return nil
        }
    }
}

public enum Readiness {
    public static func canGoOnRoute(_ availability: Availability, _ delivery: DeliveryState, hasPoint: Bool) -> Bool {
        availability.isReady && delivery == .waiting && hasPoint
    }
}
