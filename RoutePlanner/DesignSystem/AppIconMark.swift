import SwiftUI

// The app icon drawn in code, on the same 1024 grid as the original artwork.
struct AppIconMark: View {
    let size: CGFloat

    private static let grid: CGFloat = 1024

    var body: some View {
        Canvas { context, canvas in
            let scale = canvas.width / Self.grid
            context.scaleBy(x: scale, y: scale)

            context.fill(
                Path(roundedRect: CGRect(x: 0, y: 0, width: 1024, height: 1024), cornerRadius: 230),
                with: .color(Theme.iconBackground)
            )
            for x in [268, 472, 676] {
                for y in [296, 558] {
                    context.fill(
                        Path(roundedRect: CGRect(x: x, y: y, width: 80, height: 170), cornerRadius: 40),
                        with: .color(Theme.iconRoute.opacity(0.3))
                    )
                }
            }

            var route = Path()
            route.move(to: CGPoint(x: 206, y: 760))
            for point in [(206, 244), (614, 244), (614, 512), (818, 512), (818, 700)] {
                route.addLine(to: CGPoint(x: point.0, y: point.1))
            }
            context.stroke(
                route,
                with: .color(Theme.iconRoute),
                style: StrokeStyle(lineWidth: 52, lineCap: .round, lineJoin: .round)
            )
            context.fill(
                Path(roundedRect: CGRect(x: 160, y: 736, width: 92, height: 92), cornerRadius: 24),
                with: .color(Theme.iconRoute)
            )
            context.fill(Path(ellipseIn: CGRect(x: 758, y: 680, width: 120, height: 120)), with: .color(Theme.iconTarget))
            context.fill(Path(ellipseIn: CGRect(x: 796, y: 718, width: 44, height: 44)), with: .color(Theme.iconRoute))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
