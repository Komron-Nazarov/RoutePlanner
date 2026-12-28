//
//  DayTotalScreen.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import RasonCore
import SwiftData
import SwiftUI

/// The tab with the money of today and of the past days.
struct CashScreen: View {
    @Environment(SellerNavigation.self) private var navigation
    @Query private var days: [WorkDay]

    var body: some View {
        NavigationStack {
            Group {
                if days.contains(where: { $0.closedAt != nil || $0.startedAt != nil || !$0.records.isEmpty }) {
                    DayTotalScreen(isClosing: false)
                } else {
                    EmptyTab(
                        title: "Касса пуста", symbol: "banknote",
                        text: "Здесь видно, сколько денег должно быть в руках. Касса начнётся с первого маршрута или оплаты.",
                        button: "К маршруту"
                    ) { navigation.tab = .map }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .screenBackground()
                }
            }
            .navigationTitle("Касса")
            .toolbar { RoleToolbarItem(role: .seller) }
        }
    }
}

struct DayTotalScreen: View {
    let isClosing: Bool

    @Environment(Dispatcher.self) private var dispatcher
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \WorkDay.createdAt, order: .reverse) private var days: [WorkDay]
    @State private var counted: Money?
    @State private var isConfirming = false

    private var day: WorkDay? { days.first { $0.closedAt == nil } }
    private var closed: [WorkDay] { days.filter { $0.closedAt != nil } }

    var body: some View {
        ScrollView {
            VStack(spacing: Metrics.spacingL) {
                if let day {
                    let total = day.total
                    count(expected: total.expected)
                    DayRows(total: total)
                } else {
                    ContentUnavailableView("День ещё не начат", systemImage: "banknote", description: Text("Касса начнётся с маршрута или оплаты."))
                }
                if !isClosing { history }
            }
            .padding(Metrics.spacingL)
            .readableWidth()
        }
        .scrollDismissesKeyboard(.interactively)
        .screenBackground()
        .navigationTitle("Касса")
        .navigationBarTitleDisplayMode(isClosing ? .inline : .automatic)
        .toolbar { if isClosing { ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } } } }
        .bottomActions {
            if day != nil {
                Button { isConfirming = true } label: { Label(counted == nil ? "Впиши, сколько в руках" : "Закрыть день", systemImage: "checkmark") }
                    .buttonStyle(.filled(.money))
                    .disabled(counted == nil)
            }
        }
        .confirmationDialog(closingText, isPresented: $isConfirming, titleVisibility: .visible) {
            Button("Закрыть день") {
                dispatcher.closeDay(counted: counted ?? .zero)
                dismiss()
            }
        }
    }

    private var closingText: String {
        let left = day?.ahead.filter { $0.kind == .delivery }.count ?? 0
        return left > 0 ? "Не доставлено: \(Format.orders(left)). Они останутся на следующий день." : "Закрыть день? Потом цифры не изменить."
    }

    private func count(expected: Money) -> some View {
        VStack(spacing: Metrics.spacingL) {
            BanknoteStacks(expected: expected, counted: counted)
            HStack(alignment: .top) {
                caption(expected.text) { Text("должно быть") }
                caption(counted?.text ?? "—") {
                    if let counted { DifferenceLabel(difference: counted - expected) } else { Text("в руках") }
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            MoneyField(title: "Сколько в руках", money: $counted)
                .padding(Metrics.spacingL)
                .background(Theme.surfaceSecondary, in: .rect(cornerRadius: Metrics.radiusM))
        }
        .card()
    }

    private func caption(_ value: String, @ViewBuilder title: () -> some View) -> some View {
        VStack(spacing: 2) {
            Text(value).font(Typography.sum).foregroundStyle(Theme.textPrimary)
            title().font(Typography.small).foregroundStyle(Theme.textSecondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var history: some View {
        if !closed.isEmpty {
            VStack(alignment: .leading, spacing: Metrics.spacingM) {
                Text("Прошлые дни").font(Typography.headline).foregroundStyle(Theme.textPrimary).accessibilityAddTraits(.isHeader)
                ForEach(closed.prefix(30)) { day in
                    let total = day.total
                    HStack {
                        Text(Format.day(day.createdAt)).foregroundStyle(Theme.textSecondary)
                        Spacer()
                        Text((total.cash + total.transfers).text).foregroundStyle(Theme.textPrimary)
                        if let difference = total.difference {
                            Text(difference.signedText)
                                .foregroundStyle(difference == .zero ? Theme.money : difference < .zero ? Theme.danger : Theme.pickupText)
                                .frame(minWidth: 64, alignment: .trailing)
                        }
                    }
                    .font(Typography.bodyStrong.monospacedDigit())
                    .accessibilityElement(children: .combine)
                }
            }
            .card()
        }
    }
}

struct DifferenceLabel: View {
    let difference: Money

    var body: some View {
        Label(text, systemImage: difference == .zero ? "checkmark" : "exclamationmark.triangle.fill")
            .font(Typography.bodyStrong.monospacedDigit())
            .foregroundStyle(difference == .zero ? Theme.money : difference < .zero ? Theme.danger : Theme.pickupText)
    }

    private var text: String {
        if difference == .zero { return "сходится" }
        return (difference < .zero ? "не хватает " : "лишние ") + difference.magnitude.text
    }
}

/// Two stacks of banknotes: the difference is seen before it is read.
struct BanknoteStacks: View {
    let expected: Money
    let counted: Money?

    var body: some View {
        HStack(alignment: .bottom, spacing: Metrics.spacingXL) {
            stack(height(expected), color: Theme.done)
            VStack(spacing: 0) {
                if let counted {
                    if counted < expected {
                        Rectangle()
                            .strokeBorder(Theme.danger, style: StrokeStyle(lineWidth: 3, dash: [6, 4]))
                            .frame(height: max(12, height(expected) - height(counted)))
                    } else if counted > expected {
                        Rectangle().fill(Theme.pickup).frame(height: max(8, height(counted) - height(expected)))
                    }
                    stack(height(min(counted, expected)), color: Theme.money)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .frame(height: Metrics.stackHeight + 12, alignment: .bottom)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.separator).frame(height: 4) }
        .animation(Motion.screen, value: counted)
        .accessibilityHidden(true)
    }

    private func height(_ money: Money) -> CGFloat {
        let top = max(expected.dirams, counted?.dirams ?? 0, 1)
        return Metrics.stackHeight * CGFloat(max(money.dirams, 0)) / CGFloat(top)
    }

    private func stack(_ height: CGFloat, color: Color) -> some View {
        Canvas { context, size in
            var y = size.height
            while y > 0 {
                context.fill(Path(CGRect(x: 0, y: max(0, y - 9), width: size.width, height: min(9, y))), with: .color(color))
                y -= 11
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: max(height, 1))
    }
}

struct DayRows: View {
    let total: DayTotal

    var body: some View {
        VStack(spacing: 0) {
            row("wallet.pass.fill", Theme.surfaceSecondary, Theme.textPrimary, "Размен утром", total.float.signedText)
            row("banknote.fill", Theme.money, Theme.onAccent, "Наличные", total.cash.signedText)
            row("shippingbox.fill", Theme.pickup, Theme.onPickup, "Оплата карго", (-total.cargoCash).text)
            if total.refundsCash > .zero {
                row("arrow.uturn.backward", Theme.danger, Theme.onAccent, "Возвраты", (-total.refundsCash).text)
            }
            if total.ownMoney > .zero {
                row("person.fill", Theme.surfaceSecondary, Theme.textPrimary, "Доплачено из своих", total.ownMoney.signedText)
            }
            row("iphone", Theme.delivery, Theme.onAccent, "Переводы, не в кассе", total.transfers.text)
        }
        .card()
    }

    private func row(_ symbol: String, _ fill: Color, _ ink: Color, _ title: String, _ value: String) -> some View {
        HStack(spacing: Metrics.spacingM) {
            SquareIcon(symbol: symbol, fill: fill, ink: ink, size: 34)
            Text(title).foregroundStyle(Theme.textPrimary)
            Spacer()
            Text(value).font(Typography.bodyStrong.monospacedDigit()).foregroundStyle(Theme.textPrimary)
        }
        .frame(minHeight: 48)
        .accessibilityElement(children: .combine)
    }
}
