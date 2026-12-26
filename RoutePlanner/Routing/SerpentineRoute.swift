// The simplest way pickers are taught to walk: every aisle that has something to pick
// is walked from end to end, one after another. The middle aisle is not used.
struct SerpentineRoute {
    let order: Order

    private static let lastRow = Warehouse.rows - 1

    // The shorter of the two directions.
    func route() -> Route {
        let fromLeft = route(startingFromLeft: true)
        let fromRight = route(startingFromLeft: false)
        return fromRight.steps < fromLeft.steps ? fromRight : fromLeft
    }

    func route(startingFromLeft: Bool) -> Route {
        let aisles = Set(order.items.map(\.product.address.pickPoint.x))
            .sorted { startingFromLeft ? $0 < $1 : $0 > $1 }

        var walk = [Warehouse.depot]
        for aisle in aisles {
            let isAtFront = walk[walk.count - 1].y == 0
            extend(&walk, to: GridPoint(x: aisle, y: walk[walk.count - 1].y))
            if aisle == aisles.last && isAtFront {
                // No reason to go to the far end when the way home starts at the front.
                extend(&walk, to: GridPoint(x: aisle, y: deepestRow(in: aisle)))
                extend(&walk, to: GridPoint(x: aisle, y: 0))
            } else {
                extend(&walk, to: GridPoint(x: aisle, y: isAtFront ? Self.lastRow : 0))
            }
        }
        extend(&walk, to: Warehouse.depot)
        return split(walk)
    }

    private func deepestRow(in aisle: Int) -> Int {
        order.items.map(\.product.address.pickPoint).filter { $0.x == aisle }.map(\.y).max() ?? 0
    }

    // Moves are always along one axis.
    private func extend(_ walk: inout [GridPoint], to target: GridPoint) {
        var point = walk[walk.count - 1]
        while point != target {
            point = GridPoint(
                x: point.x + (target.x - point.x).signum(),
                y: point.y + (target.y - point.y).signum()
            )
            walk.append(point)
        }
    }

    // Items are picked the first time the walk passes their cell.
    private func split(_ walk: [GridPoint]) -> Route {
        var items: [OrderItem] = []
        var legs: [Leg] = []
        var start = 0
        var remaining = order.items
        for (index, point) in walk.enumerated() {
            while let found = remaining.firstIndex(where: { $0.product.address.pickPoint == point }) {
                items.append(remaining.remove(at: found))
                legs.append(Leg(path: Array(walk[start...index])))
                start = index
            }
        }
        legs.append(Leg(path: Array(walk[start...])))
        return Route(items: items, legs: legs)
    }
}
