import SwiftUI

// Top view of the warehouse. Row 0 with the depot is at the bottom, as the picker sees it.
struct PlanView: View {
    let route: Route
    var previousRoute: Route?
    var isOptimal = true
    var isAnimated = true
    var currentStep: Int?
    var status: (Int) -> StepStatus = { _ in .pending }

    var body: some View {
        GeometryReader { proxy in
            let layout = PlanLayout(size: proxy.size)
            ZStack {
                PlanFloor(layout: layout)
                if let previousRoute {
                    RouteLine(cells: previousRoute.cells, layout: layout)
                        .stroke(Theme.planPreviousRoute, style: layout.dashedStroke)
                }
                routeLines(layout)
                depot(layout)
                markers(layout)
            }
        }
        .aspectRatio(PlanLayout.aspectRatio, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel(accessibilitySummary)
    }

    @ViewBuilder
    private func routeLines(_ layout: PlanLayout) -> some View {
        if let currentStep {
            let walked = route.legs.prefix(currentStep).flatMap(\.path)
            let ahead = route.legs.dropFirst(currentStep + 1).flatMap(\.path)
            // Solid base, so the dashed route doesn't show through the faded one.
            RouteLine(cells: route.cells, layout: layout)
                .stroke(Theme.planFloor, style: layout.stroke(Metrics.planLine))
            RouteLine(cells: walked, layout: layout)
                .stroke(Theme.route.opacity(Metrics.planWalkedOpacity), style: layout.stroke(Metrics.planLine))
            RouteLine(cells: ahead, layout: layout)
                .stroke(Theme.route.opacity(Metrics.planAheadOpacity), style: layout.stroke(Metrics.planLine))
            RouteLine(cells: route.legs[currentStep].path, layout: layout)
                .stroke(Theme.route, style: layout.stroke(Metrics.planCurrentLine))
        } else if isOptimal {
            DrawnRoute(route: route, layout: layout, isAnimated: isAnimated)
                .id(route)
        } else {
            RouteLine(cells: route.cells, layout: layout)
                .stroke(Theme.planPreviousRoute, style: layout.dashedStroke)
        }
    }

    private func depot(_ layout: PlanLayout) -> some View {
        Image(systemName: "shippingbox.fill")
            .font(Typography.planLabel(cell: layout.cell * Metrics.planDepot))
            .foregroundStyle(Theme.onAccent)
            .frame(width: layout.cell * Metrics.planDepot, height: layout.cell * Metrics.planDepot)
            .background(Theme.route, in: .rect(cornerRadius: layout.cell * Metrics.planRackRadius))
            .position(layout.center(of: Warehouse.depot))
    }

    private func markers(_ layout: PlanLayout) -> some View {
        ForEach(Array(route.items.enumerated()), id: \.element) { index, item in
            StepBadge(
                number: index + 1,
                status: status(index),
                size: layout.cell * Metrics.planMarker,
                font: Typography.planLabel(cell: layout.cell),
                isHighlighted: isOptimal && currentStep == nil
            )
            .position(layout.center(of: item.product.address.cell))
        }
    }

    private var accessibilitySummary: String {
        let stops = route.items.enumerated()
            .map { "\($0.offset + 1): \($0.element.product.address)" }
            .joined(separator: ", ")
        return "План склада, вид сверху. Порядок обхода: \(stops)"
    }
}

struct PlanLayout {
    private static let letterRow = 1
    static let aspectRatio = CGFloat(Warehouse.columns) / CGFloat(Warehouse.rows + letterRow)

    let cell: CGFloat

    init(size: CGSize) {
        cell = min(
            size.width / CGFloat(Warehouse.columns),
            size.height / CGFloat(Warehouse.rows + Self.letterRow)
        )
    }

    func center(of point: GridPoint) -> CGPoint {
        CGPoint(
            x: (CGFloat(point.x) + 0.5) * cell,
            y: (CGFloat(Warehouse.rows - 1 - point.y + Self.letterRow) + 0.5) * cell
        )
    }

    func rect(of point: GridPoint) -> CGRect {
        let center = center(of: point)
        let inset = cell * Metrics.planRackInset
        return CGRect(x: center.x - cell / 2, y: center.y - cell / 2, width: cell, height: cell)
            .insetBy(dx: inset, dy: inset)
    }

    func letterCenter(of rack: Rack) -> CGPoint {
        CGPoint(x: (CGFloat(rack.column) + 0.5) * cell, y: cell / 2)
    }

    func stroke(_ width: CGFloat) -> StrokeStyle {
        StrokeStyle(lineWidth: cell * width, lineCap: .round, lineJoin: .round)
    }

    var dashedStroke: StrokeStyle {
        StrokeStyle(lineWidth: cell * Metrics.planPreviousLine, dash: Metrics.planDash.map { $0 * cell })
    }
}

private struct PlanFloor: View {
    let layout: PlanLayout

    var body: some View {
        Canvas { context, _ in
            for rack in Rack.allCases {
                context.draw(
                    Text(rack.rawValue)
                        .font(Typography.planLabel(cell: layout.cell))
                        .foregroundStyle(Theme.textSecondary),
                    at: layout.letterCenter(of: rack)
                )
                for row in Warehouse.rackRows {
                    context.fill(
                        Path(
                            roundedRect: layout.rect(of: GridPoint(x: rack.column, y: row)),
                            cornerRadius: layout.cell * Metrics.planRackRadius
                        ),
                        with: .color(Theme.planRack)
                    )
                }
            }
        }
    }
}

private struct DrawnRoute: View {
    let route: Route
    let layout: PlanLayout
    let isAnimated: Bool

    @State private var progress = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            RouteLine(cells: route.cells, layout: layout)
                .trim(from: 0, to: progress)
                .stroke(Theme.route, style: layout.stroke(Metrics.planLine))
            RouteArrows(route: route, layout: layout)
                .stroke(Theme.onAccent, style: layout.stroke(Metrics.planPreviousLine))
                .opacity(progress)
        }
        .onAppear {
            withAnimation(isAnimated && !reduceMotion ? Motion.routeDrawing : nil) { progress = 1 }
        }
    }
}

private struct RouteLine: Shape {
    let cells: [GridPoint]
    let layout: PlanLayout

    func path(in rect: CGRect) -> Path {
        Path { $0.addLines(cells.map(layout.center)) }
    }
}

// One chevron in the middle of every leg that is long enough to hold it.
private struct RouteArrows: Shape {
    let route: Route
    let layout: PlanLayout

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let size = layout.cell * Metrics.planArrow / 2
        for leg in route.legs where leg.steps > 2 {
            let from = layout.center(of: leg.path[leg.steps / 2])
            let to = layout.center(of: leg.path[leg.steps / 2 + 1])
            let dx = (to.x - from.x) / layout.cell
            let dy = (to.y - from.y) / layout.cell
            let tip = CGPoint(x: (from.x + to.x) / 2, y: (from.y + to.y) / 2)
            path.move(to: CGPoint(x: tip.x - (dx + dy) * size, y: tip.y - (dy + dx) * size))
            path.addLine(to: tip)
            path.addLine(to: CGPoint(x: tip.x - (dx - dy) * size, y: tip.y - (dy - dx) * size))
        }
        return path
    }
}
