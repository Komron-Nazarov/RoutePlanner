// Enough to continue picking after the app was closed. The route is built again from the stops.
struct SavedPicking: Codable, Equatable {
    let order: Order
    let usesOptimalOrder: Bool
    // Positions in the order. An item is listed twice when the picker comes back to it.
    let stops: [Int]
    let statuses: [StepStatus]

    var isValid: Bool {
        !stops.isEmpty
            && stops.allSatisfy(order.items.indices.contains)
            && statuses.count <= stops.count
            && order.items.allSatisfy { Warehouse.rackRows.contains($0.product.address.row) }
    }
}
