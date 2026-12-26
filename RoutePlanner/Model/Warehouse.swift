enum Rack: String, CaseIterable, Codable, Sendable {
    case a = "A", b = "B", c = "C", d = "D", e = "E", f = "F", g = "G", h = "H"

    var column: Int {
        switch self {
        case .a: 1
        case .b: 2
        case .c: 4
        case .d: 5
        case .e: 7
        case .f: 8
        case .g: 10
        case .h: 11
        }
    }

    // Racks stand back to back in pairs, so each one opens to a single aisle.
    var aisleColumn: Int {
        switch self {
        case .a, .c, .e, .g: column - 1
        case .b, .d, .f, .h: column + 1
        }
    }
}

struct CellAddress: Hashable, Codable, Sendable, CustomStringConvertible {
    let rack: Rack
    let row: Int

    init(_ rack: Rack, _ row: Int) {
        precondition(Warehouse.rackRows.contains(row), "No rack in row \(row)")
        self.rack = rack
        self.row = row
    }

    var cell: GridPoint { GridPoint(x: rack.column, y: row) }

    // Where the picker stands to reach the cell.
    var pickPoint: GridPoint { GridPoint(x: rack.aisleColumn, y: row) }

    var description: String {
        row < 10 ? "\(rack.rawValue)-0\(row)" : "\(rack.rawValue)-\(row)"
    }
}

struct Warehouse: Hashable, Sendable {
    static let columns = 13
    static let rows = 13
    static let rackRows = Array(1...5) + Array(7...11)
    static let middleRow = 6
    static let shelvesPerCell = 3
    static let placesPerShelf = 4
    static let depot = GridPoint(x: 6, y: 0)

    private static let rackCells = Set(
        Rack.allCases.flatMap { rack in
            rackRows.map { GridPoint(x: rack.column, y: $0) }
        }
    )

    var cellSize = 1.5

    func isWalkable(_ point: GridPoint) -> Bool {
        (0..<Self.columns).contains(point.x)
            && (0..<Self.rows).contains(point.y)
            && !Self.rackCells.contains(point)
    }

    func meters(_ steps: Int) -> Double {
        Double(steps) * cellSize
    }
}
