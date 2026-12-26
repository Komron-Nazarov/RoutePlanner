import Testing
@testable import RoutePlanner

struct DistanceMatrixTests {
    private let warehouse = Warehouse()
    private let matrix = RouteOptimizer(order: .sample, warehouse: Warehouse()).matrix

    @Test func coversDepotAndEveryItem() {
        #expect(matrix.points.count == 9)
        #expect(matrix.points.first == GridPoint(x: 6, y: 0))
    }

    @Test func isSymmetricWithZeroDiagonal() {
        for i in matrix.points.indices {
            #expect(matrix.steps[i][i] == 0)
            for j in matrix.points.indices {
                #expect(matrix.steps[i][j] == matrix.steps[j][i])
            }
        }
    }

    @Test func pathsStayInAislesAndMatchDistances() {
        for i in matrix.points.indices {
            for j in matrix.points.indices {
                let path = matrix.path(from: i, to: j)
                #expect(path.first == matrix.points[i])
                #expect(path.last == matrix.points[j])
                #expect(path.count - 1 == matrix.steps[i][j])
                #expect(path.allSatisfy(warehouse.isWalkable))
                for (from, to) in zip(path, path.dropFirst()) {
                    #expect(abs(from.x - to.x) + abs(from.y - to.y) == 1)
                }
            }
        }
    }

    @Test func walksAroundRacks() {
        // Three cells apart in a straight line, but racks A and B are in between.
        let matrix = DistanceMatrix(
            points: [GridPoint(x: 0, y: 3), GridPoint(x: 3, y: 3)],
            warehouse: warehouse
        )
        #expect(matrix.steps[0][1] == 9)
    }

    @Test func racksOpenToTheRightAisle() {
        #expect(CellAddress(.h, 10).cell == GridPoint(x: 11, y: 10))
        #expect(CellAddress(.h, 10).pickPoint == GridPoint(x: 12, y: 10))
        #expect(CellAddress(.a, 2).pickPoint == GridPoint(x: 0, y: 2))
        for rack in Rack.allCases {
            for row in Warehouse.rackRows {
                let address = CellAddress(rack, row)
                #expect(!warehouse.isWalkable(address.cell))
                #expect(warehouse.isWalkable(address.pickPoint))
            }
        }
    }
}
