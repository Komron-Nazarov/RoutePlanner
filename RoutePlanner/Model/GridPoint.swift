struct GridPoint: Hashable, Sendable {
    let x: Int
    let y: Int

    var neighbors: [GridPoint] {
        [
            GridPoint(x: x, y: y + 1),
            GridPoint(x: x + 1, y: y),
            GridPoint(x: x, y: y - 1),
            GridPoint(x: x - 1, y: y)
        ]
    }
}
