import SwiftUI

// Pinch to zoom, twist to turn by quarters, drag when zoomed in. Buttons do the same without gestures.
struct InteractiveScene: View {
    let route: Route
    let previousRoute: Route?
    let isOptimal: Bool
    let isAnimated: Bool
    let currentStep: Int?
    let status: (Int) -> StepStatus

    @State private var turn = SceneTurn()
    @State private var zoom = 1.0
    @State private var pan = CGSize.zero
    @GestureState private var pinch = 1.0
    @GestureState private var drag = CGSize.zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            WarehouseScene(
                route: route,
                previousRoute: previousRoute,
                isOptimal: isOptimal,
                isAnimated: isAnimated,
                currentStep: currentStep,
                status: status,
                camera: .overview(turn: turn, zoom: zoom)
            )
            .id(turn)
            .transition(.opacity)
            // Redrawing on every pinch step would be too slow, so the picture is scaled until fingers are lifted.
            .scaleEffect(pinch)
            .offset(limited(pan + drag, in: proxy.size))
            .contentShape(.rect)
            .gesture(twist.simultaneously(with: pinchToZoom(in: proxy.size)))
            .highPriorityGesture(dragToPan(in: proxy.size), including: zoom > 1 ? .all : .subviews)
            .onTapGesture(count: 2) {
                animate { setZoom(zoom > 1 ? 1 : SceneMetrics.doubleTapZoom, in: proxy.size) }
            }
        }
        .aspectRatio(IsoProjection.aspectRatio, contentMode: .fit)
        .clipShape(.rect(cornerRadius: Metrics.radiusL))
        .overlay(alignment: .bottomTrailing) { buttons }
    }

    private var buttons: some View {
        HStack(spacing: Metrics.spacingM) {
            if zoom > 1 {
                button("Показать весь склад", symbol: "arrow.down.right.and.arrow.up.left") {
                    zoom = 1
                    pan = .zero
                }
            }
            button("Повернуть склад", symbol: "rotate.right") { turn = turn.turned(by: 1) }
        }
    }

    private func button(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button { animate(action) } label: {
            Image(systemName: symbol)
                .font(Typography.headline)
                .foregroundStyle(Theme.textPrimary)
                .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                .background(Theme.surface, in: .circle)
                // The circle has a fixed size, a bigger icon would not fit.
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
        .accessibilityLabel(title)
    }

    private var twist: some Gesture {
        RotateGesture(minimumAngleDelta: .degrees(10)).onEnded { value in
            let quarters = Int((value.rotation.degrees / 90).rounded(.toNearestOrAwayFromZero))
            // A short twist still counts as one quarter.
            let step = quarters == 0 && abs(value.rotation.degrees) > 25 ? (value.rotation.degrees > 0 ? 1 : -1) : quarters
            if step != 0 { animate { turn = turn.turned(by: step) } }
        }
    }

    private func pinchToZoom(in size: CGSize) -> some Gesture {
        MagnifyGesture()
            .updating($pinch) { value, scale, _ in scale = value.magnification }
            .onEnded { setZoom(zoom * $0.magnification, in: size) }
    }

    private func dragToPan(in size: CGSize) -> some Gesture {
        DragGesture()
            .updating($drag) { value, offset, _ in offset = value.translation }
            .onEnded { pan = limited(pan + $0.translation, in: size) }
    }

    private func setZoom(_ value: Double, in size: CGSize) {
        let old = zoom
        zoom = min(max(value, 1), SceneMetrics.maximumZoom)
        pan = limited(CGSize(width: pan.width * zoom / old, height: pan.height * zoom / old), in: size)
    }

    private func limited(_ offset: CGSize, in size: CGSize) -> CGSize {
        let x = size.width * (zoom - 1) / 2
        let y = size.height * (zoom - 1) / 2
        return CGSize(width: min(max(offset.width, -x), x), height: min(max(offset.height, -y), y))
    }

    private func animate(_ action: () -> Void) {
        withAnimation(reduceMotion ? nil : Motion.screen, action)
    }
}

private func + (left: CGSize, right: CGSize) -> CGSize {
    CGSize(width: left.width + right.width, height: left.height + right.height)
}
