import Foundation

enum Format {
    private static let locale = Locale(identifier: "ru_RU")

    static func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)).locale(locale))
    }

    static func meters(_ value: Double) -> String {
        "\(number(value)) м"
    }

    static func distance(_ meters: Double) -> String {
        meters < 1000 ? self.meters(meters) : "\(number(meters / 1000)) км"
    }

    static func clock(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        let rest = total % 60
        return "\(total / 60):\(rest < 10 ? "0" : "")\(rest)"
    }

    static func duration(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        let minutes = total / 60
        let rest = total % 60
        if minutes == 0 { return "\(rest) с" }
        return rest == 0 ? "\(minutes) мин" : "\(minutes) мин \(rest) с"
    }

    static func savings(_ percent: Int) -> String {
        percent > 0 ? "−\(percent)%" : "0%"
    }

    static func count(_ value: Int, _ one: String, _ few: String, _ many: String) -> String {
        let word: String
        switch (value % 10, value % 100) {
        case (_, 11...14): word = many
        case (1, _): word = one
        case (2...4, _): word = few
        default: word = many
        }
        return "\(number(Double(value))) \(word)"
    }
}
