//
//  Money.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import Foundation

/// Whole dirams, 100 in one somoni, so sums never pick up rounding errors.
public struct Money: Hashable, Comparable, Codable, Sendable {
    public var dirams: Int

    public static let zero = Money(dirams: 0)

    public init(dirams: Int) {
        self.dirams = dirams
    }

    public init(somoni: Int) {
        dirams = somoni * 100
    }

    /// Reads what a person types: "1 250", "95,5" or "95.50".
    public init?(text: String) {
        let clean = text.filter { !$0.isWhitespace }.replacingOccurrences(of: ",", with: ".")
        let parts = clean.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count), parts[0].count <= 9,
              parts.allSatisfy({ $0.allSatisfy { ("0"..."9").contains($0) } }),
              let whole = Int(parts[0]) else { return nil }
        var rest = 0
        if parts.count == 2, !parts[1].isEmpty {
            guard parts[1].count <= 2, let value = Int(parts[1]) else { return nil }
            rest = parts[1].count == 1 ? value * 10 : value
        }
        dirams = whole * 100 + rest
    }

    public static func + (left: Money, right: Money) -> Money { Money(dirams: left.dirams + right.dirams) }
    public static func - (left: Money, right: Money) -> Money { Money(dirams: left.dirams - right.dirams) }
    public static func += (left: inout Money, right: Money) { left = left + right }
    public static prefix func - (value: Money) -> Money { Money(dirams: -value.dirams) }
    public static func < (left: Money, right: Money) -> Bool { left.dirams < right.dirams }

    public var magnitude: Money { Money(dirams: abs(dirams)) }

    /// "1 250" or "95,50", without the currency.
    public var text: String {
        let value = abs(dirams)
        var digits = String(value / 100)
        var index = digits.count - 3
        while index > 0 {
            digits.insert("\u{00A0}", at: digits.index(digits.startIndex, offsetBy: index))
            index -= 3
        }
        if value % 100 != 0 {
            let rest = value % 100
            digits += "," + (rest < 10 ? "0" : "") + String(rest)
        }
        return (dirams < 0 ? "−" : "") + digits
    }

    public var signedText: String {
        dirams > 0 ? "+" + text : text
    }
}

extension Sequence where Element == Money {
    public func total() -> Money {
        reduce(.zero, +)
    }
}
