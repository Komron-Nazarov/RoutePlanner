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

    static func returnTitle(_ visit: ReturnVisit, currentStep: Int) -> String {
        let address = visit.item.product.address
        guard visit.position > currentStep else { return "Вернуться к \(address) сейчас" }
        return "Вернуться к \(address) после \(visit.route.items[visit.position - 1].product.address)"
    }

    // "07–11", the same two digits as in cell addresses.
    static func rows(_ rows: [Int]) -> String {
        guard let first = rows.min(), let last = rows.max() else { return "" }
        return [first, last].map { $0 < 10 ? "0\($0)" : "\($0)" }.joined(separator: "–")
    }

    // Similar products differ in the last part of the article number.
    static func article(_ sku: String) -> (start: String, ending: String) {
        guard let dash = sku.lastIndex(of: "-") else { return ("", sku) }
        return (String(sku[...dash]), String(sku[sku.index(after: dash)...]))
    }

    @MainActor
    static func mainAction(_ viewModel: PickingViewModel) -> String {
        if viewModel.isReturning { return "Вернуться на упаковку" }
        if viewModel.isPicking { return "Продолжить с шага \(viewModel.currentStep + 1)" }
        return "Начать сборку"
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
