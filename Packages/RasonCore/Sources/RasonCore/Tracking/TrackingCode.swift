//
//  TrackingCode.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 28/12/26.
//

import Foundation

/// The secret that opens one order. Made on the phone, so it can be shared without a network.
public struct TrackingCode: Hashable, Identifiable, Sendable {
    public static let length = 12
    /// No 0, O, 1, I and L: they are easy to mix up when a code is read out loud.
    public static let alphabet = Array("23456789ABCDEFGHJKMNPQRSTUVWXYZ")

    public let text: String
    public var id: String { text }

    /// The system generator is cryptographically secure on Apple platforms.
    public static func random() -> TrackingCode {
        var generator = SystemRandomNumberGenerator()
        return random(using: &generator)
    }

    public static func random(using generator: inout some RandomNumberGenerator) -> TrackingCode {
        TrackingCode(unchecked: String((0..<length).map { _ in alphabet.randomElement(using: &generator)! }))
    }

    private init(unchecked text: String) {
        self.text = text
    }

    public init?(_ text: String) {
        let clean = text.uppercased().filter { !$0.isWhitespace && $0 != "-" }
        guard clean.count == Self.length, clean.allSatisfy(Self.alphabet.contains) else { return nil }
        self.text = clean
    }

    /// Accepts a code, a link or the whole message with a link in it.
    public init?(anywhereIn text: String) {
        if let code = TrackingCode(text) {
            self = code
            return
        }
        if let mark = text.range(of: TrackingLink.path, options: .caseInsensitive) {
            let tail = text[mark.upperBound...].prefix { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
            guard let code = TrackingCode(String(tail)) else { return nil }
            self = code
            return
        }
        for match in text.uppercased().matches(of: /\b[2-9A-HJKMNP-Z]{4}[ -]?[2-9A-HJKMNP-Z]{4}[ -]?[2-9A-HJKMNP-Z]{4}\b/) {
            if let code = TrackingCode(String(match.output)) {
                self = code
                return
            }
        }
        return nil
    }

    /// AB23 CD45 EF67
    public var grouped: String {
        stride(from: 0, to: text.count, by: 4)
            .map { String(text.dropFirst($0).prefix(4)) }
            .joined(separator: " ")
    }
}

public enum TrackingLink {
    /// The only place with the scheme in code. Info.plist repeats it in CFBundleURLTypes, a test compares them.
    public static let scheme = "tezroute"
    static let path = "track/"

    public static func url(_ code: TrackingCode) -> URL {
        URL(string: "\(scheme)://\(path)\(code.text)")!
    }

    public static func code(from url: URL) -> TrackingCode? {
        guard url.scheme?.lowercased() == scheme, url.host()?.lowercased() == "track" else { return nil }
        return TrackingCode(url.lastPathComponent)
    }
}
