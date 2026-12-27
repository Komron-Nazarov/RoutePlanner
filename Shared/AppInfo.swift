//
//  AppInfo.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import Foundation

enum AppInfo {
    /// Set once, in the APP_DISPLAY_NAME build setting.
    static var displayName: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? ""
    }

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    static let signature = "by Komron Nazarov"
    static let contact = URL(string: "https://github.com/Komron-Nazarov/RoutePlanner/issues")!
}
