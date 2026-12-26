struct DistanceMatrix: Sendable {
    let points: [GridPoint]
    // Kept in cells rather than meters, so comparing routes never hits rounding.
    let steps: [[Int]]
    private let trees: [PathTree]

    init(points: [GridPoint], warehouse: Warehouse) {
        let finder = PathFinder(warehouse: warehouse)
        let trees = points.map(finder.search)

        self.points = points
        self.trees = trees
        steps = trees.map { tree in
            points.map { point in
                guard let steps = tree.steps[point] else {
                    preconditionFailure("No way to reach \(point)")
                }
                return steps
            }
        }
    }

    func path(from start: Int, to end: Int) -> [GridPoint] {
        trees[start].path(to: points[end])
    }
}
