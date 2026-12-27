//
//  RoutePlanner.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import Foundation

public enum StopKind: String, Codable, Sendable {
    case pickup, delivery, dropOff
}

public struct RouteTask: Hashable, Sendable {
    public let id: UUID
    public let kind: StopKind
    public let coordinate: Coordinate
    /// The pickup that has to happen before this delivery.
    public let pickupID: UUID?

    public init(id: UUID, kind: StopKind, coordinate: Coordinate, pickupID: UUID? = nil) {
        self.id = id
        self.kind = kind
        self.coordinate = coordinate
        self.pickupID = pickupID
    }
}

public struct RoutePlan: Equatable, Sendable {
    public let order: [UUID]
    /// Road metres in the order the tasks were given, and after optimization.
    public let before: Double
    public let after: Double

    public init(order: [UUID], before: Double, after: Double) {
        self.order = order
        self.before = before
        self.after = after
    }

    public var savedPercent: Int {
        before > 0 ? max(0, Int(((before - after) / before * 100).rounded())) : 0
    }
}

public struct RoutePlanner: Sendable {
    public enum PlanError: Error, Equatable {
        case noRoad
    }

    private let roads: RoadGraph

    public init(roads: RoadGraph) {
        self.roads = roads
    }

    /// Pickups go before deliveries in the "before" order, the finish is always last.
    public func plan(from start: Coordinate, tasks: [RouteTask], finish: Coordinate) throws -> RoutePlan {
        let given = tasks.filter { $0.kind == .pickup } + tasks.filter { $0.kind != .pickup }
        let nodes = try ([start] + given.map(\.coordinate) + [finish]).map { point in
            guard let node = roads.nearestNode(to: point) else { throw PlanError.noRoad }
            return node
        }
        let wanted = Set(nodes)
        var rows: [Int: [Double]] = [:]
        for node in wanted {
            let routes = roads.routes(from: node, to: wanted)
            rows[node] = try nodes.map { other in
                guard let route = routes[other] else { throw PlanError.noRoad }
                return route.distance
            }
        }
        let position = Dictionary(uniqueKeysWithValues: given.enumerated().map { ($1.id, $0 + 1) })
        var pickups: [Int: Int] = [:]
        for task in given {
            if let pickupID = task.pickupID, let pickup = position[pickupID] { pickups[position[task.id]!] = pickup }
        }
        let optimizer = RouteOptimizer(distances: nodes.map { rows[$0]! }, pickups: pickups)
        let order = Array(given.indices).map { $0 + 1 }
        let best = optimizer.optimize(order)
        return RoutePlan(order: best.map { given[$0 - 1].id }, before: optimizer.length(order), after: optimizer.length(best))
    }

    public func leg(from start: Coordinate, to finish: Coordinate) -> RoadGraph.Route? {
        guard let from = roads.nearestNode(to: start), let to = roads.nearestNode(to: finish) else { return nil }
        return roads.route(from: from, to: to)
    }
}

/// Rough arrival times: road metres, average speed and minutes at every stop.
public struct Schedule: Sendable {
    public var speed: Double
    public var minutesPerStop: Double

    public init(kilometresPerHour: Double, minutesPerStop: Double) {
        speed = kilometresPerHour / 3.6
        self.minutesPerStop = minutesPerStop
    }

    public func arrivals(legs: [Double], from start: Date) -> [Date] {
        var seconds = 0.0
        return legs.enumerated().map { index, metres in
            seconds += metres / speed + (index > 0 ? minutesPerStop * 60 : 0)
            return start.addingTimeInterval(seconds)
        }
    }

    /// Clients get a round time, always rounded up.
    public static func rounded(_ date: Date, minutes: Double = 5) -> Date {
        let step = minutes * 60
        return Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / step).rounded(.up) * step)
    }
}
