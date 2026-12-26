extension Route {
    func spokenSummary(of picture: String) -> String {
        let stops = items.enumerated()
            .map { "\($0.offset + 1): \($0.element.product.address)" }
            .joined(separator: ", ")
        return "\(picture). Порядок обхода: \(stops)"
    }
}

enum PickText {
    static func direction(to item: OrderItem, leg: Leg, warehouse: Warehouse) -> String {
        let rack = item.product.address.rack.rawValue
        let distance = Format.meters(warehouse.meters(leg.steps))
        switch leg.side(of: item.product.address) {
        case .left: return "\(distance), стеллаж \(rack) будет слева"
        case .right: return "\(distance), стеллаж \(rack) будет справа"
        case nil: return "Вы уже на месте, стеллаж \(rack) рядом"
        }
    }

    static func location(_ product: Product) -> String {
        "Полка \(product.shelf) · место \(product.place)"
    }

    static func spokenStep(_ step: Int, of total: Int, item: OrderItem) -> String {
        let units = Format.count(item.quantity, "штука", "штуки", "штук")
        return "Шаг \(step) из \(total). Ячейка \(item.product.address), полка \(item.product.shelf), "
            + "место \(item.product.place). \(item.product.name), \(units)"
    }
}
