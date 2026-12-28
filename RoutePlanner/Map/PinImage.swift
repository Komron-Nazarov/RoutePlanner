//
//  PinImage.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import RasonCore
import SwiftUI
import UIKit

/// Square is pick up, circle is deliver, hexagon is hand in the money.
struct StopShape: Shape {
    let kind: StopKind

    func path(in rect: CGRect) -> Path {
        switch kind {
        case .pickup: return Path(roundedRect: rect, cornerRadius: rect.width * 0.3)
        case .delivery: return Path(ellipseIn: rect)
        case .dropOff:
            var path = Path()
            path.addLines([(0.25, 0.04), (0.75, 0.04), (1, 0.5), (0.75, 0.96), (0.25, 0.96), (0, 0.5)].map {
                CGPoint(x: rect.minX + rect.width * $0.0, y: rect.minY + rect.height * $0.1)
            })
            path.closeSubpath()
            return path
        }
    }
}

enum PinImage {
    static func name(_ pin: CityScene.Pin) -> String {
        "\(pin.kind.rawValue)-\(pin.number ?? 0)-\(pin.state)"
    }

    /// Holds the room for the route line, nothing is drawn.
    static var clear: UIImage { UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).image { _ in } }

    @MainActor
    static func make(_ pin: CityScene.Pin, isDark: Bool) -> UIImage {
        let size: CGFloat = switch pin.state {
        case .next: 48
        case .open: 36
        case .done, .failed: 24
        }
        let stem: CGFloat = pin.state == .next ? 26 : 0
        let format = UIGraphicsImageRendererFormat.preferred()
        let traits = UITraitCollection(userInterfaceStyle: isDark ? .dark : .light)
        let bounds = CGSize(width: size + 8, height: size + 8 + stem)
        return UIGraphicsImageRenderer(size: bounds, format: format).image { context in
            traits.performAsCurrent {
                let canvas = context.cgContext
                let rim = CGRect(x: 4, y: 2, width: size, height: size)
                if stem > 0 {
                    UIColor.white.setFill()
                    UIBezierPath(roundedRect: CGRect(x: bounds.width / 2 - 2, y: size - 2, width: 4, height: stem + 6), cornerRadius: 2).fill()
                }
                canvas.setShadow(offset: CGSize(width: 0, height: 2), blur: 4, color: UIColor.black.withAlphaComponent(0.3).cgColor)
                canvas.addPath(StopShape(kind: pin.kind).path(in: rim).cgPath)
                canvas.setFillColor(UIColor.white.cgColor)
                canvas.fillPath()
                canvas.setShadow(offset: .zero, blur: 0, color: nil)
                canvas.addPath(StopShape(kind: pin.kind).path(in: rim.insetBy(dx: 3, dy: 3)).cgPath)
                canvas.setFillColor(UIColor(pin.fill).resolvedColor(with: traits).cgColor)
                canvas.fillPath()
                draw(pin, in: rim, color: UIColor(pin.ink).resolvedColor(with: traits))
            }
        }
    }

    private static func draw(_ pin: CityScene.Pin, in rect: CGRect, color: UIColor) {
        if pin.state == .open || pin.state == .next, let number = pin.number, pin.kind == .delivery {
            let font = UIFont.monospacedDigitSystemFont(ofSize: rect.width * 0.42, weight: .heavy)
            let text = NSAttributedString(string: String(number), attributes: [.font: font, .foregroundColor: color])
            let size = text.size()
            text.draw(at: CGPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2))
            return
        }
        let symbol = switch pin.state {
        case .done: "checkmark"
        case .failed: "xmark"
        default: pin.kind.symbol
        }
        let configuration = UIImage.SymbolConfiguration(pointSize: rect.width * 0.4, weight: .bold)
        guard let image = UIImage(systemName: symbol, withConfiguration: configuration)?.withTintColor(color, renderingMode: .alwaysOriginal) else { return }
        image.draw(at: CGPoint(x: rect.midX - image.size.width / 2, y: rect.midY - image.size.height / 2))
    }
}

private extension CityScene.Pin {
    var fill: Color {
        switch state {
        case .open, .next: kind.color
        case .done: Theme.done
        case .failed: Theme.danger
        }
    }

    var ink: Color {
        switch state {
        case .open, .next: kind.onColor
        case .done: .white
        case .failed: Theme.onAccent
        }
    }
}

extension StopKind {
    var symbol: String {
        switch self {
        case .pickup: "shippingbox.fill"
        case .delivery: "house.fill"
        case .dropOff: "banknote.fill"
        }
    }

    var color: Color {
        switch self {
        case .pickup: Theme.pickup
        case .delivery: Theme.delivery
        case .dropOff: Theme.money
        }
    }

    var onColor: Color { self == .pickup ? Theme.onPickup : Theme.onAccent }

    var verb: String {
        switch self {
        case .pickup: "Забрать"
        case .delivery: "Доставить"
        case .dropOff: "Сдать"
        }
    }
}
