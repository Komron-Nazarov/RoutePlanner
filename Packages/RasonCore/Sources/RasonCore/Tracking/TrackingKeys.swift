//
//  TrackingKeys.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 28/12/26.
//

import Foundation

/// Address and public key of the server. A secret key is refused: whoever has the app could read it.
public struct TrackingKeys: Equatable, Sendable {
    public enum Problem: Error, Equatable, Sendable {
        case missing, wrongAddress, secretKey, wrongKey
    }

    public let url: URL
    public let key: String

    /// The address comes without "https://", because "//" starts a comment in xcconfig files.
    public static func read(address: String?, key: String?) -> Result<TrackingKeys, Problem> {
        let address = clean(address), key = clean(key)
        guard !address.isEmpty, !key.isEmpty else { return .failure(.missing) }
        if key.hasPrefix("sb_secret_") { return .failure(.secretKey) }
        if !key.hasPrefix("sb_publishable_") {
            guard let role = role(in: key) else { return .failure(.wrongKey) }
            guard role == "anon" else { return .failure(.secretKey) }
        }
        let host = address.replacing(/^https?:\/\//, with: "").trimmingCharacters(in: ["/"])
        let isLocal = host.hasPrefix("127.0.0.1") || host.hasPrefix("localhost")
        guard host.contains(".") || isLocal, host.wholeMatch(of: /[A-Za-z0-9.-]+(:[0-9]+)?/) != nil,
              let url = URL(string: (isLocal ? "http://" : "https://") + host) else { return .failure(.wrongAddress) }
        return .success(TrackingKeys(url: url, key: key))
    }

    private static func clean(_ text: String?) -> String {
        let text = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines.union(["\""]))
        return text.hasPrefix("$(") ? "" : text
    }

    /// Old keys are tokens with the role inside.
    private static func role(in token: String) -> String? {
        let parts = token.split(separator: ".")
        guard parts.count == 3 else { return nil }
        var body = parts[1].replacing("-", with: "+").replacing("_", with: "/")
        body += String(repeating: "=", count: (4 - body.count % 4) % 4)
        guard let data = Data(base64Encoded: String(body)) else { return nil }
        struct Claims: Decodable { let role: String }
        return try? JSONDecoder().decode(Claims.self, from: data).role
    }
}
