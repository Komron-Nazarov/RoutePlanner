import CoreGraphics
import simd

// Quarter turns of the warehouse. The view angle never changes, the grid is turned under it.
struct SceneTurn: Hashable, Sendable {
    private(set) var quarter = 0

    func turned(by quarters: Int) -> SceneTurn {
        SceneTurn(quarter: ((quarter + quarters) % 4 + 4) % 4)
    }

    func apply(_ point: SIMD2<Double>) -> SIMD2<Double> {
        let last = Double(Warehouse.columns - 1)
        return switch quarter {
        case 1: [point.y, last - point.x]
        case 2: [last - point.x, last - point.y]
        case 3: [last - point.y, point.x]
        default: point
        }
    }
}

// Isometric view. After the turn x goes down to the right, y goes up to the right and z goes up.
struct IsoProjection: Hashable, Sendable {
    private static let widthInUnits = 26.8
    private static let aboveCenter = 11.0
    private static let belowCenter = 8.4
    private static let slope = 1 / 3.0.squareRoot()
    static let aspectRatio = widthInUnits / (aboveCenter + belowCenter)

    // Half the width of one cell on screen.
    let unit: Double
    let turn: SceneTurn

    init(width: Double, turn: SceneTurn = SceneTurn()) {
        unit = width / Self.widthInUnits
        self.turn = turn
    }

    var size: CGSize {
        CGSize(width: unit * Self.widthInUnits, height: unit * (Self.aboveCenter + Self.belowCenter))
    }

    // Takes a position that is already turned.
    func point(_ position: SIMD3<Double>) -> CGPoint {
        let middle = Double(Warehouse.columns - 1)
        return CGPoint(
            x: size.width / 2 + (position.x + position.y - middle) * unit,
            y: (Self.aboveCenter + (position.x - position.y) * Self.slope - position.z * 2 * Self.slope) * unit
        )
    }

    func floorPoint(_ position: SIMD2<Double>, height: Double = 0) -> CGPoint {
        let turned = turn.apply(position)
        return point([turned.x, turned.y, height])
    }

    func floorPoint(_ cell: GridPoint, height: Double = 0) -> CGPoint {
        floorPoint([Double(cell.x), Double(cell.y)], height: height)
    }
}
