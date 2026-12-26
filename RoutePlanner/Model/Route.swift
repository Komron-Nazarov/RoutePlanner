struct Leg: Hashable, Sendable {
    // Every cell walked, both ends included.
    let path: [GridPoint]

    var steps: Int { path.count - 1 }
}

struct Route: Hashable, Sendable {
    let items: [OrderItem]
    // One leg per item, plus the way back to the depot.
    let legs: [Leg]

    var steps: Int { legs.reduce(0) { $0 + $1.steps } }
    var cells: [GridPoint] { legs.flatMap(\.path) }

    // The item is skipped here, but the picker comes back to it further on.
    func isRepeated(after step: Int) -> Bool {
        items[(step + 1)...].contains(items[step])
    }

    func isReturn(_ step: Int) -> Bool {
        items[..<step].contains(items[step])
    }

    func meters(in warehouse: Warehouse) -> Double {
        warehouse.meters(steps)
    }

    func seconds(in warehouse: Warehouse, speed: Double = 1.2) -> Double {
        meters(in: warehouse) / speed
    }

    func savingsPercent(comparedTo other: Route) -> Int {
        guard other.steps > 0 else { return 0 }
        return Int((Double(other.steps - steps) / Double(other.steps) * 100).rounded())
    }
}
