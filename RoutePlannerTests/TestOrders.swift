@testable import RoutePlanner

// SplitMix64. The system generator can't be seeded, and these orders must repeat on every run.
struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

extension Order {
    static func random(seed: UInt64, count: Int = 8) -> Order {
        var generator = SeededGenerator(state: seed)
        let addresses = Rack.allCases.flatMap { rack in
            Warehouse.rackRows.map { CellAddress(rack, $0) }
        }
        let items = addresses.shuffled(using: &generator).prefix(count).map { address in
            OrderItem(
                product: Product(
                    name: "Item \(address)",
                    address: address,
                    shelf: Int.random(in: 1...Warehouse.shelvesPerCell, using: &generator)
                ),
                quantity: 1
            )
        }
        return Order(number: Int(seed), items: items)
    }
}
