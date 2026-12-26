struct Product: Hashable, Codable, Sendable {
    let name: String
    let address: CellAddress
    let shelf: Int
    var place = 1
    var sku = ""
}
