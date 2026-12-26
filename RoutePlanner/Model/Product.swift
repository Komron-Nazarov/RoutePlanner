struct Product: Hashable, Sendable {
    let name: String
    let address: CellAddress
    let shelf: Int
    var place = 1
    var sku = ""
}
