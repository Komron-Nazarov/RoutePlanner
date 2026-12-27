//
//  Controls.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import RasonCore
import SwiftUI

struct FilledButtonStyle: ButtonStyle {
    enum Kind {
        case delivery, money, pickup, danger, dark, soft, softDanger
    }

    var kind = Kind.delivery
    var height = Metrics.buttonHeight

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Typography.button)
            .multilineTextAlignment(.center)
            .foregroundStyle(ink)
            .padding(.horizontal, Metrics.spacingM)
            .padding(.vertical, Metrics.spacingS)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(fill, in: .rect(cornerRadius: Metrics.radiusM))
            .contentShape(.rect(cornerRadius: Metrics.radiusM))
            .opacity(isEnabled ? 1 : Metrics.disabledOpacity)
            .opacity(configuration.isPressed ? Metrics.pressedOpacity : 1)
            .animation(Motion.press, value: configuration.isPressed)
    }

    private var fill: Color {
        switch kind {
        case .delivery: Theme.delivery
        case .money: Theme.money
        case .pickup: Theme.pickup
        case .danger: Theme.danger
        case .dark: Theme.textPrimary
        case .soft, .softDanger: Theme.surfaceSecondary
        }
    }

    private var ink: Color {
        switch kind {
        case .delivery, .money, .danger: Theme.onAccent
        case .pickup: Theme.onPickup
        case .dark: Theme.background
        case .soft: Theme.textPrimary
        case .softDanger: Theme.danger
        }
    }
}

extension ButtonStyle where Self == FilledButtonStyle {
    static func filled(_ kind: FilledButtonStyle.Kind, height: CGFloat = Metrics.buttonHeight) -> FilledButtonStyle {
        FilledButtonStyle(kind: kind, height: height)
    }
}

extension View {
    func card() -> some View {
        padding(Metrics.spacingL)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: .rect(cornerRadius: Metrics.radiusL))
    }

    func screenBackground() -> some View {
        background(Theme.background.ignoresSafeArea())
    }

    func readableWidth() -> some View {
        frame(maxWidth: Metrics.contentWidth).frame(maxWidth: .infinity)
    }

    func bottomActions(@ViewBuilder _ actions: () -> some View) -> some View {
        safeAreaInset(edge: .bottom) {
            actions()
                .padding(.horizontal, Metrics.spacingL)
                .padding(.vertical, Metrics.spacingM)
                .readableWidth()
                .background(Theme.surface.ignoresSafeArea(edges: .bottom))
        }
    }

    func errorAlert(_ message: Binding<String?>) -> some View {
        alert(
            "Не получилось",
            isPresented: Binding(get: { message.wrappedValue != nil }, set: { if !$0 { message.wrappedValue = nil } })
        ) {
            Button("Понятно") {}
        } message: {
            Text(message.wrappedValue ?? "")
        }
    }
}

struct StopBadge: View {
    let kind: StopKind
    var number: Int?
    var size = Metrics.badge

    var body: some View {
        StopShape(kind: kind)
            .fill(kind.color)
            .frame(width: size, height: size)
            .overlay {
                if let number {
                    Text(number, format: .number)
                        .font(.system(size: size * 0.42, weight: .heavy).monospacedDigit())
                } else {
                    Image(systemName: kind.symbol).font(.system(size: size * 0.42, weight: .bold))
                }
            }
            .foregroundStyle(kind.onColor)
            .accessibilityHidden(true)
    }
}

struct SquareIcon: View {
    let symbol: String
    var fill = Theme.surfaceSecondary
    var ink = Theme.textPrimary
    var size = Metrics.badge

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.42, weight: .bold))
            .foregroundStyle(ink)
            .frame(width: size, height: size)
            .background(fill, in: .rect(cornerRadius: size * 0.3))
            .accessibilityHidden(true)
    }
}

struct ProgressLine: View {
    let part: Double
    var color = Theme.delivery

    var body: some View {
        Capsule()
            .fill(Theme.surfaceSecondary)
            .overlay {
                GeometryReader { proxy in
                    Capsule().fill(color).frame(width: proxy.size.width * min(max(part, 0), 1))
                }
            }
            .frame(height: Metrics.bar)
            .accessibilityHidden(true)
    }
}

/// Sum field in somoni. Keeps the text while it is being typed.
struct MoneyField: View {
    let title: String
    @Binding var money: Money?
    @State private var text = ""

    var body: some View {
        HStack {
            TextField(title, text: $text)
                .keyboardType(.decimalPad)
                .font(Typography.bodyStrong.monospacedDigit())
                .accessibilityLabel(title + ", сомони")
            Text("сомони").foregroundStyle(Theme.textSecondary).accessibilityHidden(true)
        }
        .onAppear { text = money.map(plain) ?? "" }
        .onChange(of: text) { money = Money(text: text) }
        .onChange(of: money) { if let money, Money(text: text) != money { text = plain(money) } }
    }

    private func plain(_ money: Money) -> String {
        money.text.filter { !$0.isWhitespace }
    }
}

struct DemoTag: View {
    var body: some View {
        Text("демо")
            .font(Typography.small.bold())
            .foregroundStyle(Theme.background)
            .padding(.horizontal, Metrics.spacingS)
            .padding(.vertical, Metrics.spacingXS)
            .background(Theme.textPrimary, in: .rect(cornerRadius: Metrics.spacingS))
            .accessibilityLabel("Демо-режим, данные вымышленные")
    }
}

enum Format {
    /// Never breaks in the middle of the number.
    static func phone(_ text: String) -> String {
        text.replacingOccurrences(of: " ", with: "\u{00A0}")
    }

    static func kilometres(_ metres: Double) -> String {
        (metres / 1_000).formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "ru_RU"))) + " км"
    }

    static func duration(_ seconds: Double) -> String {
        Duration.seconds((seconds / 60).rounded(.up) * 60)
            .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    static func time(_ date: Date) -> String {
        Schedule.rounded(date).formatted(date: .omitted, time: .shortened)
    }

    static func day(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated))
    }

    static func boxes(_ count: Int) -> String {
        plural(count, "коробка", "коробки", "коробок")
    }

    static func orders(_ count: Int) -> String {
        plural(count, "заказ", "заказа", "заказов")
    }

    static func stops(_ count: Int) -> String {
        plural(count, "точка", "точки", "точек")
    }

    static func plural(_ count: Int, _ one: String, _ few: String, _ many: String) -> String {
        let tens = count % 100, ones = count % 10
        let word = (11...14).contains(tens) ? many : ones == 1 ? one : (2...4).contains(ones) ? few : many
        return "\(count) \(word)"
    }
}
