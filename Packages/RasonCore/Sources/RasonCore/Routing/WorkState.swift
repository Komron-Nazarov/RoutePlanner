//
//  WorkState.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 28/12/26.
//

/// The four parts of a working day, in the order they happen.
public enum WorkStep: Int, CaseIterable, Sendable {
    case orders, route, delivery, cash
}

/// The one thing the seller has to do now.
public enum NextAction: String, CaseIterable, Sendable {
    case setShop, addOrder, waitForBatch, receive, addPoint, buildRoute, start, drive, countCash

    public var step: WorkStep {
        switch self {
        case .setShop, .addOrder, .waitForBatch, .receive, .addPoint: .orders
        case .buildRoute, .start: .route
        case .drive: .delivery
        case .countCash: .cash
        }
    }
}

/// What is known about the day, enough to say what comes next.
public struct WorkState: Equatable, Sendable {
    public enum Route: Sendable {
        case none, draft, driving, lastStop
    }

    public var hasShop: Bool
    public var route: Route
    /// Batches that have arrived and are not checked yet.
    public var toReceive: Int
    /// Orders that can go on a route now.
    public var ready: Int
    /// Goods are here, but there is no point on the map.
    public var withoutPoint: Int
    public var inTransit: Int
    /// Money was taken and the day is still open.
    public var hasOpenCash: Bool

    public init(
        hasShop: Bool, route: Route = .none, toReceive: Int = 0, ready: Int = 0,
        withoutPoint: Int = 0, inTransit: Int = 0, hasOpenCash: Bool = false
    ) {
        self.hasShop = hasShop
        self.route = route
        self.toReceive = toReceive
        self.ready = ready
        self.withoutPoint = withoutPoint
        self.inTransit = inTransit
        self.hasOpenCash = hasOpenCash
    }

    public var next: NextAction {
        switch route {
        case .driving: return .drive
        case .lastStop: return .countCash
        case .draft: return .start
        case .none: break
        }
        if !hasShop { return .setShop }
        if toReceive > 0 { return .receive }
        if ready > 0 { return .buildRoute }
        if withoutPoint > 0 { return .addPoint }
        if hasOpenCash { return .countCash }
        return inTransit > 0 ? .waitForBatch : .addOrder
    }
}
