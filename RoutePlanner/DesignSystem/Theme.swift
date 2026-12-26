import SwiftUI

enum Theme {
    static let background = Color(.appBackground)
    static let surface = Color(.surface)
    static let surfaceSecondary = Color(.surfaceSecondary)
    static let textPrimary = Color(.textPrimary)
    static let textSecondary = Color(.textSecondary)
    static let separator = Color(.hairline)

    static let route = Color(.routeAccent)
    static let routeSoft = Color(.routeSoft)
    static let collected = Color(.collected)
    static let warning = Color(.warning)
    static let onAccent = Color(.onAccent)

    static let planFloor = surface
    static let planRack = surfaceSecondary
    static let planPreviousRoute = textSecondary

    static let sceneFloor = Color(.sceneFloor)
    static let sceneGrid = Color(.sceneGrid)
    static let sceneMarking = Color(.sceneMarking)
    static let scenePost = Color(.scenePost)
    static let sceneBeam = Color(.sceneBeam)
    static let sceneCarton = Color(.sceneCarton)
    static let sceneCartonShades: [Double] = [0.88, 0.94, 1, 1.05, 1.1]
    static let sceneLight = (top: 1.0, left: 0.86, right: 0.72)
    static let sceneShadow = Color.black.opacity(0.16)
    static let sceneHelmet = Color(.sceneMarking)

    static let iconBackground = Color(.iconBlue)
    static let iconRoute = Color.white
    static let iconTarget = warning
}
