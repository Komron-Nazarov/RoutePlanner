import SwiftUI

enum Metrics {
    static let spacingXS: CGFloat = 4
    static let spacingS: CGFloat = 8
    static let spacingM: CGFloat = 12
    static let spacingL: CGFloat = 16
    static let spacingXL: CGFloat = 24
    static let contentWidth: CGFloat = 600

    static let radiusS: CGFloat = 12
    static let radiusM: CGFloat = 18
    static let radiusL: CGFloat = 24
    static let hairline: CGFloat = 1

    static let minTapTarget: CGFloat = 44
    static let buttonHeight: CGFloat = 58
    static let pickingButtonHeight: CGFloat = 64
    static let disabledOpacity = 0.4
    static let pressedOpacity = 0.8

    static let stepBadge: CGFloat = 24
    static let stepBadgeOffset: CGFloat = -6
    static let progressBar: CGFloat = 8
    static let resultBar: CGFloat = 12
    static let pageDot: CGFloat = 8
    static let pageDotActive: CGFloat = 24

    static let splashIcon: CGFloat = 120
    static let splashSignatureSpacing: CGFloat = 40
    static let aboutIcon: CGFloat = 56

    static let pictureHeight: CGFloat = 190
    static let productTile: CGFloat = 44

    static let legendLine: CGFloat = 24
    static let legendDash = StrokeStyle(lineWidth: 2, dash: [5, 4])

    // Plan sizes are fractions of a grid cell.
    static let planRackInset: CGFloat = 0.06
    static let planRackRadius: CGFloat = 0.18
    static let planLine: CGFloat = 0.2
    static let planCurrentLine: CGFloat = 0.32
    static let planPreviousLine: CGFloat = 0.09
    static let planDash: [CGFloat] = [0.3, 0.25]
    static let planMarker: CGFloat = 0.9
    static let planDepot: CGFloat = 0.8
    static let planArrow: CGFloat = 0.32
    static let planWalkedOpacity = 0.25
    static let planAheadOpacity = 0.5
}

// Line widths are fractions of the scene unit, half the width of a cell on screen.
enum SceneMetrics {
    static let routeHalo = 0.75
    static let routeLine = 0.28
    static let previousLine = 0.12
    static let hiddenLine = 0.08
    static let arrow = 0.17
    static let arrowLine = 0.1
    static let dash: [Double] = [0.5, 0.4]
    static let markingDash: [Double] = [0.6, 0.4]
    static let gridLine = 0.06
    static let markingLine = 0.09
    static let shadowBlur = 0.25

    static let badge = 1.5
    static let badgeHeight = 3.6
    static let plateHeight = 0.8
    static let plateWidth = 0.7
    static let plateDrop = 0.35
    static let detailedPlateUnit = 24.0
    static let detailedPlateHeight = 1.05
    static let detailedPlateWidth = 0.9

    static let haloOpacity = 0.18
    static let hiddenOpacity = 0.45
    static let fadedOpacity = 0.07

    static let closeUpZoom = 2.6
    static let closeUpHeight = 1.7
    static let closeUpBadge = 0.9
    static let maximumZoom = 3.0
    static let doubleTapZoom = 2.0
}

enum Motion {
    static let splashDuration = Duration.milliseconds(800)
    static let screen = Animation.easeInOut(duration: 0.35)
    static let press = Animation.easeOut(duration: 0.15)
    static let camera = Animation.easeInOut(duration: 0.8)
    static let routeDrawing = Animation.easeInOut(duration: 1.2)
}
