enum PickSide: Sendable {
    case left, right
}

extension Leg {
    // Racks are only reached from an aisle, so the last move is always along it.
    // Nil means the picker is already standing at the right spot.
    func side(of address: CellAddress) -> PickSide? {
        guard path.count > 1 else { return nil }
        let end = path[path.count - 1]
        let goesDeeper = end.y > path[path.count - 2].y
        let rackIsToTheEast = address.cell.x > end.x
        return goesDeeper == rackIsToTheEast ? .right : .left
    }
}

extension Route {
    // How many times the picker goes past the middle aisle and comes back.
    var tripsToTheBack: Int {
        var trips = 0
        var isInTheBack = false
        for cell in cells where cell.y != Warehouse.middleRow {
            let isBack = cell.y > Warehouse.middleRow
            if isBack && !isInTheBack { trips += 1 }
            isInTheBack = isBack
        }
        return trips
    }
}

enum RouteAlgorithm: String, CaseIterable, Sendable {
    case twoOpt, nearestNeighbor

    var title: String {
        switch self {
        case .twoOpt: "2-opt"
        case .nearestNeighbor: "Ближайший сосед"
        }
    }
}

extension RoutePlan {
    func route(for algorithm: RouteAlgorithm) -> Route {
        switch algorithm {
        case .twoOpt: twoOpt
        case .nearestNeighbor: nearestNeighbor
        }
    }

    // 2-opt can get stuck slightly above the best route, so only brute force can prove it.
    func isProvenBest(_ route: Route) -> Bool {
        bruteForce.map { $0.route.steps == route.steps } ?? false
    }
}
