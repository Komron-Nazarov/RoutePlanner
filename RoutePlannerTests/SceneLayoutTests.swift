import Testing
import simd
@testable import RoutePlanner

struct SceneLayoutTests {
    private let turns = (0..<4).map { SceneTurn().turned(by: $0) }

    @Test func fourTurnsBringTheSceneBack() {
        #expect(SceneTurn().turned(by: 4) == SceneTurn())
        #expect(SceneTurn().turned(by: -1) == SceneTurn().turned(by: 3))
    }

    @Test func quarterTurnsAddUp() {
        let point = SIMD2(5.0, 0.0)
        for turn in turns {
            #expect(turn.turned(by: 1).apply(point) == SceneTurn().turned(by: 1).apply(turn.apply(point)))
        }
    }

    @Test func everyRackCellIsDrawnOnce() {
        for turn in turns {
            let addresses = SceneLayout(highlighted: [:], turn: turn).blocks.flatMap(\.cells).map(\.address)
            #expect(addresses.count == Rack.allCases.count * Warehouse.rackRows.count)
            #expect(Set(addresses).count == addresses.count)
        }
    }

    @Test func farBlocksAreDrawnBeforeNearOnes() {
        for turn in turns {
            let blocks = SceneLayout(highlighted: [:], turn: turn).blocks
            for (index, block) in blocks.enumerated() {
                for later in blocks[(index + 1)...] {
                    // A later block never stands entirely behind an earlier one.
                    let isBehind = later.bounds.high.x <= block.bounds.low.x && later.bounds.low.y >= block.bounds.high.y
                    #expect(!isBehind)
                }
            }
        }
    }

    @Test func onlyTheRequestedShelfIsHighlighted() {
        let address = CellAddress(.d, 4)
        let targets = SceneLayout(highlighted: [address: 2]).blocks.flatMap(\.cells).filter { cell in
            cell.boxes.contains { $0.kind == .target }
        }
        #expect(targets.map(\.address) == [address])
        #expect(targets[0].boxes.filter { $0.kind == .target }.count == 1)
    }

    @Test func racksInFrontOfTheTargetAreFadedAndTheTargetIsNot() {
        let target = CellAddress(.e, 4)
        let cells = SceneLayout(highlighted: [target: 1], focus: target).blocks.flatMap(\.cells)
        let faded = cells.filter(\.isFaded).map(\.address)
        #expect(!faded.contains(target))
        #expect(faded.contains(CellAddress(.f, 3)))
        #expect(!faded.contains(CellAddress(.a, 9)))
        #expect(cells.count > faded.count * 4)
    }

    @Test func trackStartsAndEndsAtTheDepot() {
        let plan = RouteOptimizer(order: .random(seed: 7), warehouse: Warehouse()).plan()
        let track = RouteTrack(route: plan.naive)
        let depot = SIMD2(Double(Warehouse.depot.x), Double(Warehouse.depot.y))
        #expect(track.position(at: 0) == depot)
        #expect(track.position(at: .infinity) == depot)
        #expect(simd_distance(track.position(at: 2), track.position(at: 2.5)) == 0.5)
    }
}
