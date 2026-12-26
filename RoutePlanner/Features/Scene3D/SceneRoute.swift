import SwiftUI
import simd

// Lines on the floor, racks are painted over them.
struct SceneRoute: View, @MainActor Equatable {
    let route: Route
    let previousRoute: Route?
    let isOptimal: Bool
    let isAnimated: Bool
    let currentStep: Int?
    let projection: IsoProjection

    static func == (left: Self, right: Self) -> Bool {
        left.route == right.route && left.previousRoute == right.previousRoute
            && left.isOptimal == right.isOptimal && left.isAnimated == right.isAnimated
            && left.currentStep == right.currentStep && left.projection == right.projection
    }

    var body: some View {
        ZStack {
            if let previousRoute { dashedLine(previousRoute) }
            if let currentStep {
                line(route.legs.prefix(currentStep), opacity: Metrics.planWalkedOpacity)
                line(route.legs.dropFirst(currentStep + 1), opacity: Metrics.planAheadOpacity)
                line(route.legs[currentStep...currentStep], opacity: 1)
            } else if isOptimal {
                DrawnSceneRoute(route: route, projection: projection, isAnimated: isAnimated)
                    .id(route)
            } else {
                dashedLine(route)
            }
        }
    }

    private func line(_ legs: some Collection<Leg>, opacity: Double) -> some View {
        SceneLine(cells: legs.flatMap(\.path), projection: projection)
            .stroke(Theme.route, style: projection.stroke(SceneMetrics.routeLine))
            .opacity(opacity)
    }

    private func dashedLine(_ route: Route) -> some View {
        SceneLine(cells: route.cells, projection: projection)
            .stroke(
                Theme.planPreviousRoute,
                style: projection.stroke(SceneMetrics.previousLine, dash: SceneMetrics.dash)
            )
    }
}

// Thin dashes over the racks show where the route goes behind them.
struct HiddenSceneRoute: View {
    let cells: [GridPoint]
    let color: Color
    let projection: IsoProjection

    var body: some View {
        SceneLine(cells: cells, projection: projection)
            .stroke(color, style: projection.stroke(SceneMetrics.hiddenLine, dash: SceneMetrics.dash))
            .opacity(SceneMetrics.hiddenOpacity)
    }
}

private struct DrawnSceneRoute: View {
    let route: Route
    let projection: IsoProjection
    let isAnimated: Bool

    @State private var progress = 0.0

    var body: some View {
        RouteDrawing(route: route, projection: projection, progress: progress)
            .onAppear {
                withAnimation(isAnimated ? Motion.routeDrawing : nil) { progress = 1 }
            }
    }
}

private struct RouteDrawing: View, @MainActor Animatable {
    let route: Route
    let projection: IsoProjection
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            let line = SceneLine(cells: route.cells, projection: projection)
                .path(in: rect)
                .trimmedPath(from: 0, to: progress)
            var halo = context
            halo.opacity = SceneMetrics.haloOpacity
            halo.stroke(line, with: .color(Theme.route), style: projection.stroke(SceneMetrics.routeHalo))
            context.stroke(line, with: .color(Theme.route), style: projection.stroke(SceneMetrics.routeLine))

            var arrows = context
            arrows.opacity = progress
            arrows.stroke(
                SceneArrows(route: route, projection: projection).path(in: rect),
                with: .color(Theme.onAccent),
                style: projection.stroke(SceneMetrics.arrowLine)
            )
        }
    }
}

private struct SceneLine: Shape {
    let cells: [GridPoint]
    let projection: IsoProjection

    func path(in rect: CGRect) -> Path {
        Path { $0.addLines(cells.map { projection.floorPoint($0) }) }
    }
}

private struct SceneArrows: Shape {
    let route: Route
    let projection: IsoProjection

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for leg in route.legs where leg.steps > 2 {
            let from = leg.path[leg.steps / 2]
            let to = leg.path[leg.steps / 2 + 1]
            let move = SIMD2(Double(to.x - from.x), Double(to.y - from.y))
            let side = SIMD2(-move.y, move.x)
            let tip = SIMD2(Double(from.x), Double(from.y)) + move * 0.5
            let tail = tip - move * SceneMetrics.arrow
            path.addLines([
                projection.floorPoint(tail + side * SceneMetrics.arrow),
                projection.floorPoint(tip),
                projection.floorPoint(tail - side * SceneMetrics.arrow)
            ])
        }
        return path
    }
}

private extension IsoProjection {
    func stroke(_ width: Double, dash: [Double] = []) -> StrokeStyle {
        StrokeStyle(lineWidth: width * unit, lineCap: dash.isEmpty ? .round : .butt, lineJoin: .round, dash: dash.map { $0 * unit })
    }
}
