//
//  AppSettings.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import Foundation
import Observation
import RasonCore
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

enum AppRole: String {
    case seller, client
}

@MainActor
@Observable
final class AppSettings {
    static let speeds = [15, 20, 22, 25, 30, 40]
    static let stopMinutes = [2, 4, 6, 10, 15]
    static let retentionDays = [0, 30, 90, 365]
    static let trackingDaysChoice = [1, 3, 7, 14, 30]

    var theme: AppTheme { didSet { defaults.set(theme.rawValue, forKey: Key.theme) } }
    var speed: Int { didSet { defaults.set(speed, forKey: Key.speed) } }
    var minutesPerStop: Int { didSet { defaults.set(minutesPerStop, forKey: Key.minutesPerStop) } }
    var shopName: String { didSet { defaults.set(shopName, forKey: Key.shopName) } }
    var shop: Coordinate? { didSet { defaults.set(shop.flatMap { try? JSONEncoder().encode($0) }, forKey: Key.shop) } }
    /// 0 keeps client data until it is deleted by hand.
    var retention: Int { didSet { defaults.set(retention, forKey: Key.retention) } }
    var showsLocation: Bool { didSet { defaults.set(showsLocation, forKey: Key.showsLocation) } }
    var usesLiveActivity: Bool { didSet { defaults.set(usesLiveActivity, forKey: Key.usesLiveActivity) } }
    /// Empty until the first screen is passed.
    var role: AppRole? { didSet { defaults.set(role?.rawValue, forKey: Key.role) } }
    /// The client calls the shop here.
    var shopPhone: String { didSet { defaults.set(shopPhone, forKey: Key.shopPhone) } }
    /// How long the server keeps an order after it is closed.
    var trackingDays: Int { didSet { defaults.set(trackingDays, forKey: Key.trackingDays) } }
    /// Clients with an order on the way see where the van is.
    var sharesLocation: Bool { didSet { defaults.set(sharesLocation, forKey: Key.sharesLocation) } }
    /// The last order opened as a client.
    var lastCode: String? { didSet { defaults.set(lastCode, forKey: Key.lastCode) } }
    /// Hints of the example that were already shown.
    var seenHints: Set<String> { didSet { defaults.set(Array(seenHints), forKey: Key.seenHints) } }
    var hasAcceptedTerms: Bool { didSet { defaults.set(hasAcceptedTerms, forKey: Key.hasAcceptedTerms) } }

    var schedule: Schedule { Schedule(kilometresPerHour: Double(speed), minutesPerStop: Double(minutesPerStop)) }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        func number(_ key: String, _ allowed: [Int], _ fallback: Int) -> Int {
            let value = defaults.object(forKey: key) as? Int ?? fallback
            return allowed.contains(value) ? value : fallback
        }
        theme = defaults.string(forKey: Key.theme).flatMap(AppTheme.init) ?? .system
        speed = number(Key.speed, Self.speeds, 22)
        minutesPerStop = number(Key.minutesPerStop, Self.stopMinutes, 4)
        shopName = defaults.string(forKey: Key.shopName) ?? ""
        shop = defaults.data(forKey: Key.shop).flatMap { try? JSONDecoder().decode(Coordinate.self, from: $0) }
        retention = number(Key.retention, Self.retentionDays, 90)
        showsLocation = defaults.bool(forKey: Key.showsLocation)
        usesLiveActivity = defaults.object(forKey: Key.usesLiveActivity) as? Bool ?? true
        let hasAcceptedTerms = defaults.bool(forKey: Key.hasAcceptedTerms)
        self.hasAcceptedTerms = hasAcceptedTerms
        // Before tracking everyone was a seller.
        role = defaults.string(forKey: Key.role).flatMap(AppRole.init) ?? (hasAcceptedTerms ? .seller : nil)
        shopPhone = defaults.string(forKey: Key.shopPhone) ?? ""
        trackingDays = number(Key.trackingDays, Self.trackingDaysChoice, 7)
        sharesLocation = defaults.bool(forKey: Key.sharesLocation)
        lastCode = defaults.string(forKey: Key.lastCode)
        seenHints = Set(defaults.stringArray(forKey: Key.seenHints) ?? [])
    }

    func reset() {
        shopName = ""
        shop = nil
        showsLocation = false
        retention = 90
        shopPhone = ""
        trackingDays = 7
        sharesLocation = false
        lastCode = nil
    }

    private enum Key {
        static let theme = "theme"
        static let speed = "courierSpeed"
        static let minutesPerStop = "minutesPerStop"
        static let shopName = "shopName"
        static let shop = "shopPoint"
        static let retention = "clientDataDays"
        static let showsLocation = "showsLocation"
        static let usesLiveActivity = "usesLiveActivity"
        static let role = "role"
        static let shopPhone = "shopPhone"
        static let trackingDays = "trackingDays"
        static let sharesLocation = "sharesLocation"
        static let seenHints = "seenExampleHints"
        static let lastCode = "lastTrackingCode"
        static let hasAcceptedTerms = "hasAcceptedTerms"
    }
}
