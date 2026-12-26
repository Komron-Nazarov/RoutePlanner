// A second visit to a cell that was empty the first time.
struct ReturnVisit: Hashable, Sendable {
    let item: OrderItem
    // Step after which it is cheapest to come back. Equal to the current step count when it is right now.
    let position: Int
    let extraSteps: Int
    let route: Route
}

struct ReturnFinder {
    let warehouse: Warehouse

    // Only steps from `firstStep` on are still ahead. Their order stays the same.
    func bestVisit(to item: OrderItem, in route: Route, from firstStep: Int) -> ReturnVisit? {
        let tree = PathFinder(warehouse: warehouse).search(from: item.product.address.pickPoint)
        let stops = [Warehouse.depot] + route.items.map(\.product.address.pickPoint) + [Warehouse.depot]

        // Step i leads from stops[i] to stops[i + 1]. Standing at the empty cell, coming back at once makes no sense.
        let candidates = (firstStep..<route.legs.count).filter { stops[$0] != item.product.address.pickPoint }
        func extra(_ step: Int) -> Int? {
            guard let before = tree.steps[stops[step]], let after = tree.steps[stops[step + 1]] else { return nil }
            return before + after - route.legs[step].steps
        }
        guard
            let position = candidates.min(by: { extra($0) ?? .max < extra($1) ?? .max }),
            let extraSteps = extra(position)
        else { return nil }

        var items = route.items
        items.insert(item, at: position)
        var legs = route.legs
        legs.replaceSubrange(position...position, with: [
            Leg(path: tree.path(to: stops[position]).reversed()),
            Leg(path: tree.path(to: stops[position + 1]))
        ])
        return ReturnVisit(
            item: item,
            position: position,
            extraSteps: extraSteps,
            route: Route(items: items, legs: legs)
        )
    }
}
