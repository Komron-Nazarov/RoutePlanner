struct OrderItem: Hashable, Codable, Sendable {
    let product: Product
    let quantity: Int
}

struct Order: Hashable, Codable, Sendable {
    let number: Int
    let items: [OrderItem]

    var unitCount: Int { items.reduce(0) { $0 + $1.quantity } }
}

extension Order {
    static let sample = Order(number: 1042, items: [
        item("Наушники TWS", .init(.h, 10), shelf: 3, place: 1, sku: "TWS-01", quantity: 1),
        item("Кабель USB-C 2 м", .init(.a, 2), shelf: 1, place: 4, sku: "UC-2M", quantity: 3),
        item("Пауэрбанк 20 000 мА·ч", .init(.f, 9), shelf: 2, place: 3, sku: "PB-20K", quantity: 1),
        item("Чехол для iPhone 15", .init(.b, 10), shelf: 2, place: 2, sku: "CS-IP15", quantity: 2),
        item("Зарядка 30 Вт", .init(.g, 3), shelf: 1, place: 1, sku: "CH-30W", quantity: 1),
        item("Смарт-часы", .init(.c, 8), shelf: 3, place: 2, sku: "SW-05", quantity: 1),
        item("Колонка mini", .init(.e, 2), shelf: 1, place: 3, sku: "SP-MINI", quantity: 1),
        item("Защитное стекло", .init(.d, 4), shelf: 2, place: 4, sku: "SG-61", quantity: 4)
    ])

    // Same products in new cells, so only the route changes.
    static func random(number: Int) -> Order {
        let addresses = Rack.allCases
            .flatMap { rack in Warehouse.rackRows.map { CellAddress(rack, $0) } }
            .shuffled()
        let items = zip(sample.items.shuffled(), addresses).map { source, address in
            item(
                source.product.name,
                address,
                shelf: Int.random(in: 1...Warehouse.shelvesPerCell),
                place: Int.random(in: 1...Warehouse.placesPerShelf),
                sku: source.product.sku,
                quantity: Int.random(in: 1...4)
            )
        }
        return Order(number: number, items: items)
    }

    private static func item(
        _ name: String,
        _ address: CellAddress,
        shelf: Int,
        place: Int,
        sku: String,
        quantity: Int
    ) -> OrderItem {
        OrderItem(
            product: Product(name: name, address: address, shelf: shelf, place: place, sku: sku),
            quantity: quantity
        )
    }
}
