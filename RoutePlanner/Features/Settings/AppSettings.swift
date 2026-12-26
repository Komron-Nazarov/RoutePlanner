import SwiftUI

enum AppTheme: String, CaseIterable {
    case system, light, dark

    var title: String {
        switch self {
        case .system: "Как в системе"
        case .light: "Светлая"
        case .dark: "Тёмная"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

enum WarehouseViewMode: String, CaseIterable {
    case scene, plan

    var title: String {
        switch self {
        case .scene: "3D"
        case .plan: "2D"
        }
    }
}

@MainActor
@Observable
final class AppSettings {
    static let cellSizes = [1, 1.2, 1.5, 2]
    static let speeds = [0.8, 1, 1.2, 1.4, 1.6]

    var cellSize: Double { didSet { defaults.set(cellSize, forKey: Key.cellSize) } }
    var speed: Double { didSet { defaults.set(speed, forKey: Key.speed) } }
    var algorithm: RouteAlgorithm { didSet { defaults.set(algorithm.rawValue, forKey: Key.algorithm) } }
    var theme: AppTheme { didSet { defaults.set(theme.rawValue, forKey: Key.theme) } }
    var defaultView: WarehouseViewMode { didSet { defaults.set(defaultView.rawValue, forKey: Key.defaultView) } }
    var animatesRoute: Bool { didSet { defaults.set(animatesRoute, forKey: Key.animatesRoute) } }
    var hasSeenOnboarding: Bool { didSet { defaults.set(hasSeenOnboarding, forKey: Key.hasSeenOnboarding) } }

    var savedPicking: SavedPicking? {
        didSet { defaults.set(savedPicking.flatMap { try? JSONEncoder().encode($0) }, forKey: Key.savedPicking) }
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let cellSize = defaults.double(forKey: Key.cellSize)
        let speed = defaults.double(forKey: Key.speed)
        self.cellSize = Self.cellSizes.contains(cellSize) ? cellSize : 1.5
        self.speed = Self.speeds.contains(speed) ? speed : 1.2
        algorithm = defaults.string(forKey: Key.algorithm).flatMap(RouteAlgorithm.init) ?? .twoOpt
        theme = defaults.string(forKey: Key.theme).flatMap(AppTheme.init) ?? .system
        defaultView = defaults.string(forKey: Key.defaultView).flatMap(WarehouseViewMode.init) ?? .scene
        animatesRoute = defaults.object(forKey: Key.animatesRoute) as? Bool ?? true
        savedPicking = defaults.data(forKey: Key.savedPicking)
            .flatMap { try? JSONDecoder().decode(SavedPicking.self, from: $0) }
            .flatMap { $0.isValid ? $0 : nil }
        hasSeenOnboarding = defaults.bool(forKey: Key.hasSeenOnboarding)
    }

    private enum Key {
        static let cellSize = "cellSize"
        static let speed = "speed"
        static let algorithm = "algorithm"
        static let theme = "theme"
        static let defaultView = "defaultView"
        static let animatesRoute = "animatesRoute"
        static let savedPicking = "savedPicking"
        static let hasSeenOnboarding = "hasSeenOnboarding"
    }
}
