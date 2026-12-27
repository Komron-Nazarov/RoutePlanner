//
//  MessageParser.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import Foundation

public struct ParsedMessage: Equatable, Sendable {
    public var phones: [String]
    /// Best guess first. More than one means the person has to choose.
    public var amounts: [Money]

    public init(phones: [String], amounts: [Money]) {
        self.phones = phones
        self.amounts = amounts
    }
}

/// Finds a phone number and a sum in a message copied from Instagram.
public enum MessageParser {
    private static let phone = #"(?<![\d+])(?:\+?992[\s\-()]*)?\d(?:[\s\-()]*\d){8}(?!\d)"#
    private static let currency = #"\s*(?:сомон\p{L}*|сомони|сом(?!\p{L})|смн|somon\p{L}*|som(?!\p{L})|tjs|c\.|с\.)"#
    private static let number = #"(?<![\d.,])(\d{1,3}(?:[ \u00A0]\d{3})+|\d{1,7})(?:[.,](\d{1,2}))?"#
    private static let priceWord = #"(?:цена|сумма|итого|всего|стоит|нарх\p{L}*)[\s:\-–—]*"#

    public static func parse(_ text: String) -> ParsedMessage {
        let phones = matches(phone, in: text).map { normalizedPhone($0[0]) }
        let rest = text.replacingOccurrences(of: phone, with: " | ", options: .regularExpression)
        var found = matches(number + currency, in: rest)
        if found.isEmpty { found = matches(priceWord + number, in: rest) }
        return ParsedMessage(phones: unique(phones), amounts: unique(found.flatMap(readings)))
    }

    static func normalizedPhone(_ raw: String) -> String {
        var digits = raw.filter(\.isNumber)
        if digits.count == 12, digits.hasPrefix("992") { digits.removeFirst(3) }
        let parts = [(0, 2), (2, 5), (5, 7), (7, 9)].map { digits.dropFirst($0.0).prefix($0.1 - $0.0) }
        return "+992 " + parts.joined(separator: " ")
    }

    /// "1 260 сомони" is a thousand, but in "размер 38 260 сомони" the sum is 260.
    private static func readings(_ groups: [String]) -> [Money] {
        let rest = groups[2].isEmpty ? "" : "." + groups[2]
        let pieces = groups[1].split { $0 == " " || $0 == "\u{00A0}" }
        guard let last = pieces.last, let whole = Money(text: groups[1] + rest) else { return [] }
        guard pieces.count == 2, last.first != "0", let tail = Money(text: last + rest) else { return [whole] }
        return pieces[0].count == 1 ? [whole, tail] : [tail, whole]
    }

    private static func matches(_ pattern: String, in text: String) -> [[String]] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
            (0..<match.numberOfRanges).map { index in
                Range(match.range(at: index), in: text).map { String(text[$0]) } ?? ""
            }
        }
    }

    private static func unique<Value: Hashable>(_ values: [Value]) -> [Value] {
        var seen = Set<Value>()
        return values.filter { seen.insert($0).inserted }
    }
}
