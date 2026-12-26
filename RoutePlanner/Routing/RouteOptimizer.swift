struct RoutePlan: Sendable {
    let naive: Route
    let nearestNeighbor: Route
    let twoOpt: Route
    let serpentine: Route
    // Missing when the order is too big to try every sequence.
    let bruteForce: BruteForceResult?

    var savingsPercent: Int { twoOpt.savingsPercent(comparedTo: naive) }
}

struct BruteForceResult: Sendable {
    let route: Route
    let checkedCount: Int
}

// An actor keeps the calculation off the main thread.
actor RouteCalculator {
    func plan(for order: Order, in warehouse: Warehouse) -> RoutePlan {
        RouteOptimizer(order: order, warehouse: warehouse).plan()
    }
}

struct RouteOptimizer: Sendable {
    static let bruteForceLimit = 9

    let order: Order
    // Index 0 is the depot, item i of the order sits at i + 1.
    let matrix: DistanceMatrix

    init(order: Order, warehouse: Warehouse) {
        self.order = order
        matrix = DistanceMatrix(
            points: [Warehouse.depot] + order.items.map(\.product.address.pickPoint),
            warehouse: warehouse
        )
    }

    func plan() -> RoutePlan {
        let nearest = nearestNeighborStops()
        return RoutePlan(
            naive: route(through: naiveStops),
            nearestNeighbor: route(through: nearest),
            twoOpt: route(through: twoOptStops(from: nearest)),
            serpentine: SerpentineRoute(order: order).route(),
            bruteForce: bruteForce()
        )
    }

    private var naiveStops: [Int] { Array(matrix.points.indices.dropFirst()) }

    private func nearestNeighborStops() -> [Int] {
        var remaining = naiveStops
        var stops: [Int] = []
        var current = 0

        while !remaining.isEmpty {
            // Strict comparison: on a tie the item listed earlier in the order wins.
            var best = 0
            for candidate in remaining.indices
            where matrix.steps[current][remaining[candidate]] < matrix.steps[current][remaining[best]] {
                best = candidate
            }
            current = remaining.remove(at: best)
            stops.append(current)
        }
        return stops
    }

    private func twoOptStops(from initial: [Int]) -> [Int] {
        guard initial.count > 1 else { return initial }

        // The depot stays at both ends and is never part of a reversed segment.
        var tour = [0] + initial + [0]
        var improved = true

        while improved {
            improved = false
            for i in 1..<(tour.count - 2) {
                for j in (i + 1)..<(tour.count - 1) {
                    // Reversing i...j swaps only the two edges around it. Inner edges keep
                    // their length because the matrix is symmetric.
                    let before = matrix.steps[tour[i - 1]][tour[i]] + matrix.steps[tour[j]][tour[j + 1]]
                    let after = matrix.steps[tour[i - 1]][tour[j]] + matrix.steps[tour[i]][tour[j + 1]]
                    if after < before {
                        tour[i...j].reverse()
                        improved = true
                    }
                }
            }
        }
        return Array(tour.dropFirst().dropLast())
    }

    private func bruteForce() -> BruteForceResult? {
        guard order.items.count <= Self.bruteForceLimit else { return nil }

        var stops = naiveStops
        var best = stops
        var bestSteps = Int.max
        var checkedCount = 0

        func visit(_ position: Int, _ walked: Int) {
            let last = position == 0 ? 0 : stops[position - 1]
            if position == stops.count {
                checkedCount += 1
                let total = walked + matrix.steps[last][0]
                if total < bestSteps {
                    bestSteps = total
                    best = stops
                }
                return
            }
            for next in position..<stops.count {
                stops.swapAt(position, next)
                visit(position + 1, walked + matrix.steps[last][stops[position]])
                stops.swapAt(position, next)
            }
        }

        visit(0, 0)
        return BruteForceResult(route: route(through: best), checkedCount: checkedCount)
    }

    func route(through stops: [Int]) -> Route {
        let tour = [0] + stops + [0]
        return Route(
            items: stops.map { order.items[$0 - 1] },
            legs: zip(tour, tour.dropFirst()).map { Leg(path: matrix.path(from: $0, to: $1)) }
        )
    }
}
