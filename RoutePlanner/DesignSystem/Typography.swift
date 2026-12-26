import SwiftUI

enum Typography {
    static let screenTitle = Font.largeTitle.bold()
    static let title = Font.title2.bold()
    static let headline = Font.headline
    static let body = Font.body
    static let bodyStrong = Font.body.weight(.semibold)
    static let article = Font.title3
    static let caption = Font.subheadline
    static let captionStrong = Font.subheadline.weight(.semibold)
    static let badge = Font.caption.bold().monospacedDigit()
    static let button = Font.headline
    static let signature = Font.system(size: 15, weight: .medium)

    static let metric = Font.title2.bold().monospacedDigit()
    static let savings = Font.largeTitle.weight(.heavy).monospacedDigit()

    static let cellAddressSize: CGFloat = 56
    static let resultSize: CGFloat = 72

    static func cellAddress(_ size: CGFloat) -> Font {
        .system(size: size, weight: .bold).monospacedDigit()
    }

    static func result(_ size: CGFloat) -> Font {
        .system(size: size, weight: .heavy).monospacedDigit()
    }

    // Plan labels follow the size of a grid cell, not the text size setting.
    static func planLabel(cell: CGFloat) -> Font {
        .system(size: cell * 0.5, weight: .bold).monospacedDigit()
    }
}
