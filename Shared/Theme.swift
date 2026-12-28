//
//  Theme.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import SwiftUI
import UIKit

/// All colors, fonts and sizes of the app live in this file.
enum Theme {
    static let background = color(0xF4F3EF, 0x0E0F11)
    static let surface = color(0xFFFFFF, 0x1A1B1E)
    static let surfaceSecondary = color(0xF0EEE8, 0x26282C)
    static let separator = color(0xE2DFD8, 0x33363B)
    static let textPrimary = color(0x16181B, 0xF2F2EF)
    static let textSecondary = color(0x5D6168, 0xA6AAB1)

    static let delivery = color(0x1F5BFF, 0x5B8CFF)
    static let money = color(0x127A45, 0x3CC47A)
    static let pickup = color(0xFF7A1A, 0xFF7A1A)
    static let pickupText = color(0xA84A00, 0xFF9A50)
    static let danger = color(0xC9302C, 0xFF766B)
    static let done = color(0x74787F, 0x5C6067)

    static let onAccent = color(0xFFFFFF, 0x0E0F11)
    static let onPickup = color(0x16181B, 0x0E0F11)

    static let cartonFront = color(0xD7B184, 0xD7B184)
    static let cartonSide = color(0xA98256, 0xA98256)
    static let cartonTop = color(0xEBCB9F, 0xEBCB9F)
    static let cartonTape = color(0xF9EBD2, 0xF9EBD2)

    private static func color(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

/// Map colors are plain strings because the map style is JSON.
struct MapPalette {
    let land, road, mainRoad, roadEdge, homeLow, homeHigh, water, green, pitch, path: String
    let text, halo, route, passed, light, depotWall, depotYard: String

    static let light = MapPalette(
        land: "#EBE8E0", road: "#FFFFFF", mainRoad: "#FFE9BC", roadEdge: "#D3CEC2",
        homeLow: "#F8F5EE", homeHigh: "#E9E4D8", water: "#9CCDEB", green: "#C8E0B4",
        pitch: "#A9D09B", path: "#F7F5F0", text: "#4A4E55", halo: "#FFFFFF",
        route: "#1F5BFF", passed: "#8C9097", light: "#FFF6E6", depotWall: "#FBFAF6", depotYard: "#CFCBC0"
    )
    static let dark = MapPalette(
        land: "#15171A", road: "#363B43", mainRoad: "#4B4A45", roadEdge: "#0F1012",
        homeLow: "#2C3036", homeHigh: "#3A4049", water: "#17384F", green: "#1D3024",
        pitch: "#25402F", path: "#2A2E34", text: "#C9CCD1", halo: "#15171A",
        route: "#5B8CFF", passed: "#6C7079", light: "#C9D6FF", depotWall: "#C9CCD1", depotYard: "#3A3D42"
    )

    static let van = "#1F5BFF"
    static let vanBed = "#1746C8"
    static let vanDark = "#16181B"
    static let vanLamp = "#FFF3C4"
    static let pickup = "#FF7A1A"
    static let carton = "#D7B184"
    static let tape = "#F9EBD2"
    static let damagedCarton = "#A4452F"
    static let damagedTape = "#7A1410"
}

enum Typography {
    static let screenTitle = Font.title.bold()
    static let title = Font.title2.bold()
    static let headline = Font.headline
    static let body = Font.body
    static let bodyStrong = Font.body.weight(.semibold)
    static let caption = Font.subheadline
    static let captionStrong = Font.subheadline.weight(.semibold)
    static let small = Font.footnote
    static let badge = Font.subheadline.bold().monospacedDigit()
    static let button = Font.headline
    static let sum = Font.title2.weight(.heavy).monospacedDigit()
    static let bigSum = Font.title.weight(.heavy).monospacedDigit()
    static let appName = Font.system(.largeTitle, weight: .heavy)
    static let signature = Font.system(.callout, weight: .medium)
}

enum Metrics {
    static let spacingXS: CGFloat = 4
    static let spacingS: CGFloat = 8
    static let spacingM: CGFloat = 12
    static let spacingL: CGFloat = 16
    static let spacingXL: CGFloat = 24
    static let contentWidth: CGFloat = 600

    static let radiusS: CGFloat = 12
    static let radiusM: CGFloat = 20
    static let radiusL: CGFloat = 26
    static let radiusPanel: CGFloat = 30

    static let minTapTarget: CGFloat = 44
    static let buttonHeight: CGFloat = 58
    static let workButtonHeight: CGFloat = 72
    static let mapButton: CGFloat = 52
    static let badge: CGFloat = 36
    static let bigBadge: CGFloat = 52
    static let carton: CGFloat = 46
    static let stackHeight: CGFloat = 170
    static let splashIcon: CGFloat = 120
    static let bar: CGFloat = 10
    static let disabledOpacity = 0.4
    static let pressedOpacity = 0.8
}

enum Motion {
    static let splash = Duration.milliseconds(1_700)
    static let screen = Animation.easeInOut(duration: 0.3)
    static let press = Animation.easeOut(duration: 0.15)
    static let stamp = Animation.spring(response: 0.45, dampingFraction: 0.65)
    static let camera: TimeInterval = 1.1
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat(hex >> 16 & 0xFF) / 255,
            green: CGFloat(hex >> 8 & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
