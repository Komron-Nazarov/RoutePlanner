import Foundation

enum AppInfo {
    // Keep in sync with CFBundleDisplayName in RoutePlanner-Info.plist.
    static let displayName = "KN Pick"
    static let signature = "by Komron Nazarov"

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }
}
