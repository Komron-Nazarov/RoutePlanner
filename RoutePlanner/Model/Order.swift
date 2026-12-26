struct OrderItem: Hashable, Sendable {
    let product: Product
    let quantity: Int
}

struct Order: Hashable, Sendable {
    let number: Int
    let items: [OrderItem]
}

extension Order {
    static let sample = Order(number: 1042, items: [
        item("Наушники TWS", .init(.h, 10), shelf: 3, quantity: 1),
        item("Кабель USB-C 2 м", .init(.a, 2), shelf: 1, quantity: 3),
        item("Пауэрбанк 20 000 мА·ч", .init(.f, 9), shelf: 2, quantity: 1),
        item("Чехол для iPhone 15", .init(.b, 10), shelf: 2, quantity: 2),
        item("Зарядка 30 Вт", .init(.g, 3), shelf: 1, quantity: 1),
        item("Смарт-часы", .init(.c, 8), shelf: 3, quantity: 1),
        item("Колонка mini", .init(.e, 2), shelf: 1, quantity: 1),
        item("Защитное стекло", .init(.d, 4), shelf: 2, quantity: 4)
    ])

    private static func item(_ name: String, _ address: CellAddress, shelf: Int, quantity: Int) -> OrderItem {
        OrderItem(product: Product(name: name, address: address, shelf: shelf), quantity: quantity)
    }
}
