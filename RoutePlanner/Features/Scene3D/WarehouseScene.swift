import SwiftUI
import simd

// The warehouse drawn in isometry. Racks are cached layers, only the route and the picker move.
struct WarehouseScene: View {
    enum Camera: Equatable {
        case overview(turn: SceneTurn, zoom: Double)
        case closeUp
    }

    let route: Route
    var previousRoute: Route?
    var isOptimal = true
    var isAnimated = true
    var currentStep: Int?
    var status: (Int) -> StepStatus = { _ in .pending }
    var camera = Camera.overview(turn: SceneTurn(), zoom: 1)

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let projection = projection(in: proxy.size)
            SceneLayers(
                route: route,
                previousRoute: previousRoute,
                isOptimal: isOptimal,
                isAnimated: isAnimated && !reduceMotion,
                currentStep: currentStep,
                isCloseUp: camera == .closeUp,
                badgeSize: badgeSize(unit: projection.unit),
                status: status,
                layout: layout(turn: projection.turn),
                projection: projection,
                distance: pickerDistance
            )
            .frame(width: projection.size.width, height: projection.size.height)
            .offset(offset(in: proxy.size, projection))
            .animation(reduceMotion ? nil : Motion.camera, value: currentStep)
        }
        .accessibilityElement()
        .accessibilityLabel(route.spokenSummary(of: "Склад в 3D"))
    }

    private func projection(in size: CGSize) -> IsoProjection {
        let fitting = min(size.width, size.height * IsoProjection.aspectRatio)
        return switch camera {
        case .overview(let turn, let zoom): IsoProjection(width: fitting * zoom, turn: turn)
        case .closeUp: IsoProjection(width: size.width * SceneMetrics.closeUpZoom)
        }
    }

    // Numbers keep their size when the scene is zoomed in.
    private func badgeSize(unit: Double) -> Double {
        switch camera {
        case .overview(_, let zoom): unit / zoom * SceneMetrics.badge
        case .closeUp: unit * SceneMetrics.closeUpBadge
        }
    }

    private func offset(in size: CGSize, _ projection: IsoProjection) -> CGSize {
        var focus = CGPoint(x: projection.size.width / 2, y: projection.size.height / 2)
        if camera == .closeUp, focusAddress == nil {
            focus = projection.floorPoint(Warehouse.depot, height: SceneMetrics.closeUpHeight)
        } else if camera == .closeUp, let address = focusAddress {
            // Between the box and the picker, with room for the number above the rack.
            let cell = projection.floorPoint(address.cell, height: SceneMetrics.closeUpHeight)
            let stop = projection.floorPoint(address.pickPoint, height: SceneMetrics.closeUpHeight)
            focus = CGPoint(x: (cell.x + stop.x) / 2, y: (cell.y + stop.y) / 2)
        }
        return CGSize(width: size.width / 2 - focus.x, height: size.height / 2 - focus.y)
    }

    private var focusAddress: CellAddress? {
        currentStep.flatMap { route.items.indices.contains($0) ? route.items[$0].product.address : nil }
    }

    private func layout(turn: SceneTurn) -> SceneLayout {
        let waiting = route.items.enumerated().filter { index, _ in
            camera == .closeUp ? index == currentStep : [.pending, .current].contains(status(index))
        }
        return SceneLayout(
            highlighted: Dictionary(
                waiting.map { ($0.element.product.address, $0.element.product.shelf) },
                uniquingKeysWith: { first, _ in first }
            ),
            focus: camera == .closeUp ? focusAddress : nil,
            turn: turn
        )
    }

    // While picking, the picker stands at the cell of the current step.
    private var pickerDistance: Double {
        guard let currentStep else { return 0 }
        return Double(route.legs.prefix(currentStep + 1).reduce(0) { $0 + $1.steps })
    }
}

private struct SceneLayers: View, @MainActor Animatable {
    let route: Route
    let previousRoute: Route?
    let isOptimal: Bool
    let isAnimated: Bool
    let currentStep: Int?
    let isCloseUp: Bool
    let badgeSize: Double
    let status: (Int) -> StepStatus
    let layout: SceneLayout
    let projection: IsoProjection
    var distance: Double

    var animatableData: Double {
        get { distance }
        set { distance = newValue }
    }

    var body: some View {
        let track = RouteTrack(route: route)
        let position = track.position(at: distance)
        let viewed = projection.turn.apply(position)
        ZStack(alignment: .topLeading) {
            SceneFloor(projection: projection).equatable()
            SceneRoute(
                route: route,
                previousRoute: previousRoute,
                isOptimal: isOptimal,
                isAnimated: isAnimated,
                currentStep: currentStep,
                projection: projection
            )
            .equatable()
            ForEach(layout.blocks) { block in
                RackBlockView(block: block, projection: projection)
                    .equatable()
                    .zIndex(block.isBehind(viewed) ? 0 : 2)
            }
            PickerFigure(position: position, heading: track.heading(at: distance), projection: projection)
                .zIndex(1)
            HiddenSceneRoute(
                cells: currentStep.map { route.legs[$0].path } ?? route.cells,
                color: isOptimal ? Theme.route : Theme.planPreviousRoute,
                projection: projection
            )
            .zIndex(3)
            markers
                .zIndex(4)
        }
    }

    private var markers: some View {
        // Up close other numbers would cover the box.
        let visible = route.items.enumerated().filter { step in
            isCloseUp ? step.offset == currentStep : !route.isRepeated(after: step.offset)
        }
        return ForEach(visible, id: \.offset) { index, item in
            let cell = item.product.address.cell
            let top = projection.floorPoint(cell, height: SceneMetrics.badgeHeight)
            Path {
                $0.move(to: top)
                $0.addLine(to: projection.floorPoint(cell, height: SceneLayout.postHeight - SceneLayout.shelfHeight))
            }
            .stroke(pinColor(index), lineWidth: projection.unit * SceneMetrics.gridLine)
            StepBadge(
                number: index + 1,
                status: status(index),
                size: badgeSize,
                font: Typography.planLabel(cell: badgeSize),
                isHighlighted: isOptimal && currentStep == nil
            )
            .position(top)
        }
    }

    private func pinColor(_ index: Int) -> Color {
        status(index) == .current || (isOptimal && currentStep == nil) ? Theme.route : Theme.textSecondary
    }
}

private struct SceneFloor: View, @MainActor Equatable {
    let projection: IsoProjection

    static func == (left: Self, right: Self) -> Bool { left.projection == right.projection }

    var body: some View {
        Canvas { context, _ in
            let edge = Double(Warehouse.columns) - 0.5
            let unit = projection.unit
            let slab = SceneBox(low: [-0.5, -0.5, -SceneLayout.slabHeight], high: [edge, edge, 0], kind: .post)
            context.fill(slab, color: Theme.sceneFloor, projection: projection)

            var grid = Path()
            for index in 1..<Warehouse.columns {
                let line = Double(index) - 0.5
                grid.addLines([projection.floorPoint([line, -0.5]), projection.floorPoint([line, edge])])
                grid.addLines([projection.floorPoint([-0.5, line]), projection.floorPoint([edge, line])])
            }
            context.stroke(grid, with: .color(Theme.sceneGrid), lineWidth: unit * SceneMetrics.gridLine)

            var marking = Path()
            let middle = Double(Warehouse.middleRow)
            for y in [0.5, middle - 0.5, middle + 0.5, edge - 1] {
                marking.addLines([projection.floorPoint([-0.4, y]), projection.floorPoint([edge - 0.1, y])])
            }
            context.stroke(marking, with: .color(Theme.sceneMarking), style: StrokeStyle(
                lineWidth: unit * SceneMetrics.markingLine,
                dash: SceneMetrics.markingDash.map { $0 * unit }
            ))

            context.drawLayer { layer in
                layer.addFilter(.blur(radius: unit * SceneMetrics.shadowBlur))
                for block in SceneLayout(highlighted: [:], turn: projection.turn).blocks {
                    let l = block.bounds.low
                    let h = block.bounds.high
                    layer.fill(
                        projection.polygon(
                            [l.x, l.y - 0.4, 0], [h.x + 0.5, l.y - 0.4, 0], [h.x + 0.5, h.y, 0], [l.x, h.y, 0]
                        ),
                        with: .color(Theme.sceneShadow)
                    )
                }
            }

            var depot = Path()
            let place = SIMD2(Double(Warehouse.depot.x), Double(Warehouse.depot.y))
            depot.addLines([[-0.45, -0.45], [0.45, -0.45], [0.45, 0.45], [-0.45, 0.45]].map {
                projection.floorPoint(place + $0)
            })
            context.fill(depot, with: .color(Theme.route))
        }
    }
}

private struct RackBlockView: View, @MainActor Equatable {
    let block: RackBlock
    let projection: IsoProjection

    static func == (left: Self, right: Self) -> Bool {
        left.block == right.block && left.projection == right.projection
    }

    var body: some View {
        // The layer is only as big as the block, eight layers of the full scene would take too much memory.
        let frame = projection.frame(of: block.bounds)
        Canvas { context, _ in
            context.translateBy(x: -frame.minX, y: -frame.minY)
            for cell in block.cells {
                if cell.isFaded {
                    context.drawLayer { layer in
                        layer.opacity = SceneMetrics.fadedOpacity
                        draw(cell, in: layer)
                    }
                } else {
                    draw(cell, in: context)
                }
            }
            for rack in block.racks {
                drawPlate(of: rack, in: context)
            }
        }
        .frame(width: frame.width, height: frame.height)
        .position(x: frame.midX, y: frame.midY)
    }

    private func draw(_ cell: RackCell, in context: GraphicsContext) {
        for box in cell.boxes {
            context.fill(box, color: box.kind.color, projection: projection)
        }
    }

    // A sign like "A1" on the end of the rack that faces the viewer.
    private func drawPlate(of rack: Rack, in context: GraphicsContext) {
        guard let nearest = block.cells.last(where: { $0.address.rack == rack }), !nearest.isFaded else { return }
        let isRowEndNear = nearest.address.row == block.cells.map(\.address.row).max()
        let x = Double(rack.column)
        let y = Double(nearest.address.row) + (isRowEndNear ? 0.5 : -0.5)
        // Row numbers are only readable up close.
        let isDetailed = projection.unit > SceneMetrics.detailedPlateUnit
        let half = (isDetailed ? SceneMetrics.detailedPlateWidth : SceneMetrics.plateWidth) / 2
        let ends = [projection.floorPoint([x - half, y]), projection.floorPoint([x + half, y])]
            .sorted { $0.x < $1.x }
        let top = projection.floorPoint([x, y], height: SceneLayout.postHeight - SceneMetrics.plateDrop)
        let width = ends[1].x - ends[0].x
        let height = projection.unit * (isDetailed ? SceneMetrics.detailedPlateHeight : SceneMetrics.plateHeight)

        var plate = context
        plate.concatenate(CGAffineTransform(
            a: 1, b: (ends[1].y - ends[0].y) / width, c: 0, d: 1, tx: top.x, ty: top.y
        ))
        plate.fill(
            Path(CGRect(x: -width / 2, y: -height / 2, width: width, height: height)),
            with: .color(Theme.surface)
        )
        let letter = Text(rack.rawValue)
            .font(Typography.planLabel(cell: height))
            .foregroundStyle(Theme.textPrimary)
        guard isDetailed else { return plate.draw(letter, at: .zero) }
        plate.draw(letter, at: CGPoint(x: 0, y: -height * 0.18))
        plate.draw(
            Text(PickText.rows(block.cells.map(\.address.row)))
                .font(Typography.planLabel(cell: height * 0.45))
                .foregroundStyle(Theme.textPrimary),
            at: CGPoint(x: 0, y: height * 0.26)
        )
    }
}

private struct PickerFigure: View {
    let position: SIMD2<Double>
    let heading: SIMD2<Double>
    let projection: IsoProjection

    var body: some View {
        let area = SceneBox(low: [-1, -1, -0.2], high: [1, 1, 1.6], kind: .post)
        let center = projection.turn.apply(position)
        let frame = projection.frame(of: SceneBox(
            low: area.low + [center.x, center.y, 0],
            high: area.high + [center.x, center.y, 0],
            kind: .post
        ))
        Canvas { context, _ in
            context.translateBy(x: -frame.minX, y: -frame.minY)
            let cart = projection.turn.apply(position + heading * 0.55)
            // The cart is ahead of the picker, so it can be in front of or behind the figure.
            let isCartNear = cart.x - cart.y > center.x - center.y
            if !isCartNear { drawCart(at: cart, in: context) }
            drawPerson(at: center, in: context)
            if isCartNear { drawCart(at: cart, in: context) }
        }
        .frame(width: frame.width, height: frame.height)
        .position(x: frame.midX, y: frame.midY)
    }

    private func drawCart(at center: SIMD2<Double>, in context: GraphicsContext) {
        let box = SceneBox(
            low: [center.x - 0.22, center.y - 0.22, 0.12],
            high: [center.x + 0.22, center.y + 0.22, 0.5],
            kind: .target
        )
        context.fill(box, color: Theme.route, projection: projection)
    }

    private func drawPerson(at center: SIMD2<Double>, in context: GraphicsContext) {
        func part(_ radius: Double, _ bottom: Double, _ top: Double, _ color: Color) {
            let box = SceneBox(
                low: [center.x - radius, center.y - radius, bottom],
                high: [center.x + radius, center.y + radius, top],
                kind: .post
            )
            context.fill(box, color: color, projection: projection)
        }
        part(0.12, 0, 0.45, Theme.scenePost)
        part(0.17, 0.45, 1, Theme.sceneBeam)
        let head = projection.point([center.x, center.y, 1.18])
        let radius = projection.unit * 0.24
        let circle = CGRect(x: head.x - radius, y: head.y - radius, width: radius * 2, height: radius * 2)
        context.fill(Path(ellipseIn: circle), with: .color(Theme.sceneCarton))
        context.fill(
            Path { $0.addArc(center: head, radius: radius, startAngle: .degrees(180), endAngle: .zero, clockwise: false) },
            with: .color(Theme.sceneHelmet)
        )
    }
}
