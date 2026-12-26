import simd

struct SceneBox: Hashable, Sendable {
    enum Kind: Hashable, Sendable {
        case post, beam, target
        case carton(shade: Int)
    }

    var low: SIMD3<Double>
    var high: SIMD3<Double>
    let kind: Kind

    func turned(_ turn: SceneTurn) -> SceneBox {
        let a = turn.apply([low.x, low.y])
        let b = turn.apply([high.x, high.y])
        return SceneBox(
            low: [min(a.x, b.x), min(a.y, b.y), low.z],
            high: [max(a.x, b.x), max(a.y, b.y), high.z],
            kind: kind
        )
    }

    // Grows towards the viewer: to the right along x and down along y.
    var nearness: Double { (low.x + high.x - low.y - high.y) / 2 }
}

struct RackCell: Hashable, Sendable {
    let address: CellAddress
    let boxes: [SceneBox]
    let nearness: Double
    var isFaded = false
}

// Two racks standing back to back in one half of the warehouse.
struct RackBlock: Identifiable, Hashable, Sendable {
    let id: Int
    let racks: [Rack]
    let isBack: Bool
    let bounds: SceneBox
    // Far cells go first, so they can be painted in this order.
    let cells: [RackCell]

    func isBehind(_ position: SIMD2<Double>) -> Bool {
        bounds.high.x <= position.x || bounds.low.y >= position.y
    }
}

struct SceneLayout: Hashable, Sendable {
    static let shelfHeight = 0.85
    static let postHeight = 2.75
    static let slabHeight = 0.35

    private static let pairs: [[Rack]] = [[.a, .b], [.c, .d], [.e, .f], [.g, .h]]

    let turn: SceneTurn
    // Far blocks go first.
    let blocks: [RackBlock]

    // `highlighted` maps a cell to the shelf with the box to pick. `focus` is the cell that must stay visible.
    init(highlighted: [CellAddress: Int], focus: CellAddress? = nil, turn: SceneTurn = SceneTurn()) {
        self.turn = turn
        blocks = [false, true]
            .flatMap { isBack in Self.pairs.map { (isBack, $0) } }
            .enumerated()
            .map { index, half in
                let (isBack, racks) = half
                let rows = Warehouse.rackRows.filter { ($0 > Warehouse.middleRow) == isBack }
                let cells = racks.flatMap { rack in
                    rows.map { row in
                        let address = CellAddress(rack, row)
                        return Self.cell(address, targetShelf: highlighted[address], focus: focus, turn: turn)
                    }
                }
                let first = SIMD2(Double(racks[0].column), Double(rows[0]))
                let last = SIMD2(Double(racks[1].column), Double(rows[rows.count - 1]))
                let bounds = SceneBox(
                    low: [first.x - 0.5, first.y - 0.5, 0],
                    high: [last.x + 0.5, last.y + 0.5, Self.postHeight],
                    kind: .post
                )
                return RackBlock(
                    id: index,
                    racks: racks,
                    isBack: isBack,
                    bounds: bounds.turned(turn),
                    cells: cells.sorted { $0.nearness < $1.nearness }
                )
            }
            .sorted { $0.bounds.nearness < $1.bounds.nearness }
    }

    private static func cell(
        _ address: CellAddress,
        targetShelf: Int?,
        focus: CellAddress?,
        turn: SceneTurn
    ) -> RackCell {
        let center = turn.apply([Double(address.cell.x), Double(address.cell.y)])
        return RackCell(
            address: address,
            boxes: boxes(address, targetShelf: targetShelf).map { $0.turned(turn) }.paintingOrder(),
            nearness: center.x - center.y,
            isFaded: focus.map { hides(address, focus: $0, turn: turn) } ?? false
        )
    }

    // A cell gets in the way when it stands closer to the viewer and covers the target or the picker on screen.
    static func hides(_ address: CellAddress, focus: CellAddress, turn: SceneTurn) -> Bool {
        guard address != focus else { return false }
        let cell = turn.apply([Double(address.cell.x), Double(address.cell.y)])
        return [focus.cell, focus.pickPoint].contains { point in
            let hidden = turn.apply([Double(point.x), Double(point.y)])
            let offset = cell - hidden
            return offset.x >= 0 && offset.y <= 0 && abs(offset.x + offset.y) < 2 && offset.x - offset.y < 6
        }
    }

    private static func boxes(_ address: CellAddress, targetShelf: Int?) -> [SceneBox] {
        let x = Double(address.cell.x)
        let y = Double(address.cell.y)
        var boxes = [-0.45, 0.45].flatMap { dx in
            [-0.45, 0.45].map { dy in
                SceneBox(
                    low: [x + dx - 0.05, y + dy - 0.05, 0],
                    high: [x + dx + 0.05, y + dy + 0.05, postHeight],
                    kind: .post
                )
            }
        }

        for shelf in 1...Warehouse.shelvesPerCell {
            let floor = Double(shelf - 1) * shelfHeight + 0.1
            boxes.append(SceneBox(
                low: [x - 0.47, y - 0.47, floor - 0.08],
                high: [x + 0.47, y + 0.47, floor],
                kind: .beam
            ))
            if shelf == targetShelf {
                boxes.append(SceneBox(
                    low: [x - 0.36, y - 0.36, floor],
                    high: [x + 0.36, y + 0.36, floor + 0.55],
                    kind: .target
                ))
                continue
            }
            // Fixed pattern instead of random sizes: the warehouse must look the same every time.
            let seed = address.cell.x * 31 + address.cell.y * 17 + shelf * 7
            let height = 0.4 + Double(seed % 4) * 0.08
            let split = y + Double(seed % 3) * 0.08 - 0.08
            boxes.append(SceneBox(
                low: [x - 0.38, split + 0.02, floor],
                high: [x + 0.38, y + 0.38, floor + height],
                kind: .carton(shade: seed % 5)
            ))
            boxes.append(SceneBox(
                low: [x - 0.38, y - 0.38, floor],
                high: [x + 0.38, split - 0.02, floor + 0.72 - height * 0.4],
                kind: .carton(shade: (seed / 5) % 5)
            ))
        }
        return boxes
    }
}

private extension [SceneBox] {
    // The post nearest to the viewer covers the shelves, the other three don't.
    // Shelves go from bottom to top, boxes on one shelf from far to near.
    func paintingOrder() -> [SceneBox] {
        let posts = filter { $0.kind == .post }.sorted { $0.nearness < $1.nearness }
        let shelves = filter { $0.kind != .post }.sorted {
            $0.low.z == $1.low.z ? $0.nearness < $1.nearness : $0.low.z < $1.low.z
        }
        return posts.dropLast() + shelves + posts.suffix(1)
    }
}

// The whole route as one line of cells, without repeating the stops.
struct RouteTrack: Hashable, Sendable {
    let cells: [GridPoint]

    init(route: Route) {
        cells = route.legs.reduce(into: []) { cells, leg in
            cells.append(contentsOf: cells.isEmpty ? leg.path[...] : leg.path.dropFirst())
        }
    }

    // `distance` is counted in cells from the depot.
    func position(at distance: Double) -> SIMD2<Double> {
        let distance = min(max(distance, 0), Double(cells.count - 1))
        let from = cells[Int(distance)]
        let to = cells[min(Int(distance) + 1, cells.count - 1)]
        let part = distance - distance.rounded(.down)
        return [
            Double(from.x) + Double(to.x - from.x) * part,
            Double(from.y) + Double(to.y - from.y) * part
        ]
    }

    // Direction of the move that leads to this point.
    func heading(at distance: Double) -> SIMD2<Double> {
        let end = min(max(Int(distance.rounded(.up)), 1), cells.count - 1)
        guard end > 0 else { return [0, 1] }
        return [Double(cells[end].x - cells[end - 1].x), Double(cells[end].y - cells[end - 1].y)]
    }
}
