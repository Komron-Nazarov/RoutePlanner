struct PathFinder: Sendable {
    let warehouse: Warehouse

    // Every move costs the same, so the first time BFS reaches a cell is also the shortest way there.
    func search(from source: GridPoint) -> PathTree {
        var steps = [source: 0]
        var previous: [GridPoint: GridPoint] = [:]
        var queue = [source]
        var head = 0

        while head < queue.count {
            let current = queue[head]
            head += 1

            for next in current.neighbors where warehouse.isWalkable(next) && steps[next] == nil {
                steps[next] = steps[current]! + 1
                previous[next] = current
                queue.append(next)
            }
        }

        return PathTree(steps: steps, previous: previous)
    }
}

struct PathTree: Sendable {
    let steps: [GridPoint: Int]
    let previous: [GridPoint: GridPoint]

    // Walks back from the target to the source, then flips the result.
    func path(to target: GridPoint) -> [GridPoint] {
        var path = [target]
        while let cell = previous[path[path.count - 1]] {
            path.append(cell)
        }
        return path.reversed()
    }
}
