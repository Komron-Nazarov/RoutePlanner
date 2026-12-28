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
    enum Filter: String, CaseIterable {
        case open = "В работе", delivered = "Доставлены", problem = "Проблемы"

        var emptyText: String {
            switch self {
            case .open: "Всё развезено. Новый заказ добавляется кнопкой «+»."
            case .delivered: "Здесь будут доставленные заказы."
            case .problem: "Здесь будут отказы, возвраты и то, что не приехало."
            }
        }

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
    @Environment(SellerNavigation.self) private var navigation
    @State private var filter = Filter.open
    @State private var search = ""

    private var shown: [ShopOrder] {
        orders.filter { order in
            filter.contains(order) && (search.isEmpty || [order.client, order.phone, order.landmark].contains { $0.localizedCaseInsensitiveContains(search) })
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: Metrics.spacingM) {
                    NextStepCard()
                    if orders.isEmpty {
                        ExampleButton()
                    } else {
                        Picker("Какие заказы", selection: $filter) {
                            ForEach(Filter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                    ForEach(shown) { order in
                        NavigationLink { OrderScreen(order: order) } label: { OrderRow(order: order) }.buttonStyle(.plain)
                    }
                    if shown.isEmpty {
                        ContentUnavailableView(
                            orders.isEmpty ? "Заказов пока нет" : "Здесь пусто", systemImage: "tray",
                            description: Text(orders.isEmpty ? "Здесь будут клиенты: кому везти, куда и сколько взять денег." : filter.emptyText)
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
                RoleToolbarItem(role: .seller)
                ToolbarItem(placement: .primaryAction) {
                    Button("Новый заказ", systemImage: "plus") { navigation.sheet = .newOrder }
                }
            }
        }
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
            if !order.landmark.isEmpty {
                Text(order.landmark)
                    .font(Typography.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: Metrics.spacingM) {
                OrderRail(order: order)
                Text(order.statusText).font(Typography.small.weight(.semibold)).foregroundStyle(Theme.textSecondary)
                Spacer(minLength: 0)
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
