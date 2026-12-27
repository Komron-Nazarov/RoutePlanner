//
//  RouteOptimizer.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

/// Orders the stops between a fixed start and a fixed finish.
/// Nearest neighbour first, then 2-opt and moving short groups of stops.
public struct RouteOptimizer: Sendable {
    /// Row and column 0 is the start, the last one is the finish, the stops are in between.
    private let distances: [[Double]]
    /// For every stop, the stop that has to be visited before it.
    private let pickups: [Int: Int]

    public init(distances: [[Double]], pickups: [Int: Int] = [:]) {
        self.distances = distances
        self.pickups = pickups
    }

    private var finish: Int { distances.count - 1 }

    public func length(_ order: [Int]) -> Double {
        var total = 0.0, current = 0
        for stop in order {
            total += distances[current][stop]
            current = stop
        }
        return total + distances[current][finish]
    }

    public func isValid(_ order: [Int]) -> Bool {
        guard !pickups.isEmpty else { return true }
        var visited = Set<Int>()
        for stop in order {
            if let pickup = pickups[stop], !visited.contains(pickup) { return false }
            visited.insert(stop)
        }
        return true
    }

    /// Never longer than the given order, if that order is allowed.
    public func optimize(_ order: [Int]) -> [Int] {
        guard order.count > 1 else { return order }
        var best = improve(nearestNeighbour(order))
        if isValid(order) {
            let other = improve(order)
            if length(other) < length(best) { best = other }
        }
        return best
    }

    private func nearestNeighbour(_ order: [Int]) -> [Int] {
        var left = order, result: [Int] = [], current = 0
        while !left.isEmpty {
            let open = left.filter { stop in pickups[stop].map { !left.contains($0) } ?? true }
            guard let next = open.min(by: { distances[current][$0] < distances[current][$1] }) else {
                return result + left
            }
            result.append(next)
            left.removeAll { $0 == next }
            current = next
        }
        return result
    }

    private func improve(_ start: [Int]) -> [Int] {
        var best = start, bestLength = length(start)
        while let better = bestNeighbour(of: best, shorterThan: bestLength - 0.01) {
            best = better
            bestLength = length(better)
        }
        return best
    }

    private func bestNeighbour(of order: [Int], shorterThan limit: Double) -> [Int]? {
        var result: [Int]?, resultLength = limit
        func check(_ candidate: [Int]) {
            let value = length(candidate)
            if value < resultLength, isValid(candidate) { (result, resultLength) = (candidate, value) }
        }
        for first in order.indices {
            for last in order.indices where last > first {
                var candidate = order
                candidate[first...last].reverse()
                check(candidate)
            }
        }
        for size in 1...min(3, order.count) {
            for first in 0...(order.count - size) {
                let group = order[first..<(first + size)]
                let rest = Array(order[..<first] + order[(first + size)...])
                for position in 0...rest.count where position != first {
                    check(Array(rest[..<position]) + group + rest[position...])
                }
            }
        }
        return result
    }
}
