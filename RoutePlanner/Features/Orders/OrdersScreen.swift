//
//  OrdersScreen.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import RasonCore
import SwiftData
import SwiftUI

struct OrdersScreen: View {
    let openMap: () -> Void

    enum Filter: String, CaseIterable {
        case open = "В работе", delivered = "Доставлены", problem = "Проблемы"

        func contains(_ order: ShopOrder) -> Bool {
            let isLost = order.availability == .missing || order.availability == .damaged
            switch self {
            case .open: return order.delivery == .waiting && !isLost
            case .delivered: return order.delivery == .delivered
            case .problem: return order.delivery == .refused || order.delivery == .returned || (order.delivery == .waiting && isLost)
            }
        }
    }

    @Query(sort: \ShopOrder.createdAt, order: .reverse) private var orders: [ShopOrder]
    @Query(filter: #Predicate<WorkDay> { $0.closedAt == nil }, sort: \WorkDay.createdAt, order: .reverse) private var days: [WorkDay]
    @State private var filter = Filter.open
    @State private var search = ""
    @State private var isAdding = false

    private var shown: [ShopOrder] {
        orders.filter { order in
            filter.contains(order) && (search.isEmpty || [order.client, order.phone, order.landmark].contains { $0.localizedCaseInsensitiveContains(search) })
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: Metrics.spacingM) {
                    NavigationLink { DayTotalScreen(isClosing: false) } label: { total }.buttonStyle(.plain)
                    Picker("Какие заказы", selection: $filter) {
                        ForEach(Filter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    ForEach(shown) { order in
                        NavigationLink { OrderScreen(order: order) } label: { OrderRow(order: order) }.buttonStyle(.plain)
                    }
                    if shown.isEmpty {
                        ContentUnavailableView(
                            orders.isEmpty ? "Заказов пока нет" : "Здесь пусто", systemImage: "tray",
                            description: Text(orders.isEmpty ? "Нажми «+» и вставь сообщение клиента из директа." : "Посмотри другие вкладки списка.")
                        )
                    }
                }
                .padding(Metrics.spacingL)
                .readableWidth()
            }
            .screenBackground()
            .navigationTitle("Заказы")
            .searchable(text: $search, prompt: "Имя, телефон, ориентир")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink { SettingsScreen() } label: { Label("Настройки", systemImage: "gearshape") }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Новый заказ", systemImage: "plus") { isAdding = true }
                }
            }
            .sheet(isPresented: $isAdding) { NewOrderScreen(shipment: nil) }
        }
    }

    private var total: some View {
        let total = days.first?.total
        return HStack(spacing: Metrics.spacingM) {
            Image(systemName: "banknote.fill").accessibilityHidden(true)
            Text("Итог дня")
            Spacer()
            Text(((total?.cash ?? .zero) + (total?.transfers ?? .zero)).text).font(Typography.sum)
            Text("сомони").font(Typography.small)
        }
        .font(Typography.headline)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .foregroundStyle(Theme.background)
        .padding(Metrics.spacingL)
        .background(Theme.textPrimary, in: .rect(cornerRadius: Metrics.radiusL))
        .accessibilityElement(children: .combine)
    }
}

struct OrderRow: View {
    let order: ShopOrder

    var body: some View {
        VStack(spacing: Metrics.spacingS) {
            HStack(alignment: .firstTextBaseline) {
                Text(order.displayName).font(Typography.headline)
                Spacer()
                Text(order.amount.text).font(Typography.headline.monospacedDigit())
                    .foregroundStyle(order.delivery == .delivered ? Theme.money : Theme.textPrimary)
            }
            HStack {
                Text(order.landmark.isEmpty ? "Без ориентира" : order.landmark)
                    .font(Typography.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
                Spacer(minLength: Metrics.spacingS)
                OrderRail(order: order)
            }
        }
        .foregroundStyle(Theme.textPrimary)
        .card()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(order.displayName), \(order.amount.text) сомони")
        .accessibilityValue(order.statusText)
        .accessibilityAddTraits(.isButton)
    }
}

/// Four small signs: on the way, here, on the road, paid.
private struct OrderRail: View {
    let order: ShopOrder

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                if index > 0 { Rectangle().fill(Theme.separator).frame(width: 8, height: 3) }
                Image(systemName: step.symbol)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(step.ink)
                    .frame(width: 27, height: 27)
                    .background(step.fill, in: .circle)
            }
        }
        .fixedSize()
        .accessibilityHidden(true)
    }

    private var steps: [(symbol: String, fill: Color, ink: Color)] {
        let idle = (Theme.surfaceSecondary, Theme.textSecondary)
        func step(_ symbol: String, _ isOn: Bool, _ fill: Color, _ ink: Color) -> (String, Color, Color) {
            isOn ? (symbol, fill, ink) : (symbol, idle.0, idle.1)
        }
        let ready = order.availability.isReady
        let bad: (String, Color, Color)? = switch order.availability {
        case .missing: ("minus", Theme.danger, Theme.onAccent)
        case .damaged: ("bolt.fill", Theme.danger, Theme.onAccent)
        default: nil
        }
        let isClosed = order.delivery != .waiting
        let onRoute = isClosed || order.stops.contains { $0.day?.startedAt != nil && $0.day?.closedAt == nil }
        let last: (String, Color, Color) = switch order.delivery {
        case .refused: ("xmark", Theme.danger, Theme.onAccent)
        case .returned: ("arrow.uturn.backward", Theme.danger, Theme.onAccent)
        default: step(order.paymentMethod == .transfer ? "iphone" : "banknote.fill", order.delivery == .delivered, Theme.money, Theme.onAccent)
        }
        return [
            step("truck.box.fill", true, Theme.pickup, Theme.onPickup),
            bad ?? step("shippingbox.fill", ready, Theme.pickup, Theme.onPickup),
            step("house.fill", onRoute, Theme.delivery, Theme.onAccent),
            last
        ].map { (symbol: $0.0, fill: $0.1, ink: $0.2) }
    }
}

extension ShopOrder {
    var statusText: String {
        switch delivery {
        case .delivered: paymentMethod == .transfer ? "Доставлен, оплачен переводом" : "Доставлен, оплачен наличными"
        case .refused: "Клиент отказался"
        case .returned: "Возврат"
        case .waiting:
            switch availability {
            case .inTransit: "Едет с партией"
            case .atDepot: "Лежит в карго"
            case .onHand: point == nil ? "Готов, но нет точки на карте" : "Готов к доставке"
            case .missing: "Не приехал"
            case .damaged: "Повреждён"
            }
        }
    }
}
