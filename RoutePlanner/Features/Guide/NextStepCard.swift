//
//  NextStepCard.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 28/12/26.
//

import RasonCore
import SwiftData
import SwiftUI

extension NextAction {
    var title: String {
        switch self {
        case .setShop: "Поставь точку магазина"
        case .addOrder: "Добавь заказ"
        case .waitForBatch: "Партия ещё в пути"
        case .receive: "Партия приехала"
        case .addPoint: "Не хватает точки на карте"
        case .buildRoute: "Заказы готовы к доставке"
        case .start: "Маршрут готов"
        case .drive: "Маршрут идёт"
        case .countCash: "Посчитай деньги"
        }
    }

    var detail: String {
        switch self {
        case .setShop: "Отсюда начнётся маршрут, сюда вернутся деньги."
        case .addOrder: "Вставь сообщение клиента. Партия не нужна, если товар уже у тебя."
        case .waitForBatch: "Когда карго привезёт её, отметь «Партия прибыла»."
        case .receive: "Отметь, что приехало, а что нет."
        case .addPoint: "Без точки заказ не попадёт в маршрут."
        case .buildRoute: "Приложение само найдёт короткий порядок."
        case .start: "Проверь порядок точек и выезжай."
        case .drive: "Точки, оплата и навигатор на карте."
        case .countCash: "Сравни с тем, что должно быть, и закрой день."
        }
    }

    var button: String {
        switch self {
        case .setShop: "Поставить точку"
        case .addOrder: "Добавить заказ"
        case .waitForBatch: "К поставкам"
        case .receive: "Принять партию"
        case .addPoint: "Открыть заказ"
        case .buildRoute: "Построить маршрут"
        case .start, .drive: "К маршруту"
        case .countCash: "К кассе"
        }
    }

    var symbol: String {
        switch self {
        case .setShop, .addPoint: "mappin"
        case .addOrder: "plus"
        case .waitForBatch, .receive: "shippingbox.fill"
        case .buildRoute: "point.topleft.down.to.point.bottomright.curvepath"
        case .start, .drive: "map.fill"
        case .countCash: "banknote.fill"
        }
    }

    var kind: FilledButtonStyle.Kind {
        switch self {
        case .waitForBatch, .receive: .pickup
        case .countCash: .money
        default: .delivery
        }
    }
}

extension WorkStep {
    var title: String {
        switch self {
        case .orders: "Заказы"
        case .route: "Маршрут"
        case .delivery: "Доставка"
        case .cash: "Касса"
        }
    }

    var color: Color {
        switch self {
        case .orders: Theme.pickup
        case .route, .delivery: Theme.delivery
        case .cash: Theme.money
        }
    }
}

/// How far the day has gone. It does not look like buttons: the tabs below are for walking around.
struct StepStrip: View {
    let current: WorkStep

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.spacingXS + 2) {
            HStack(spacing: Metrics.spacingXS) {
                ForEach(WorkStep.allCases, id: \.self) { step in
                    Capsule().fill(step.rawValue <= current.rawValue ? step.color : Theme.separator).frame(height: 6)
                }
            }
            Text("Шаг \(current.rawValue + 1) из \(WorkStep.allCases.count): \(current.title.lowercased())")
                .font(Typography.small.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Says what to do now. For a new shop it is a list that ticks itself off.
struct NextStepCard: View {
    @Environment(Dispatcher.self) private var dispatcher
    @Environment(SellerNavigation.self) private var navigation
    @Query private var days: [WorkDay]
    @Query(sort: \ShopOrder.createdAt) private var orders: [ShopOrder]
    @Query(sort: \Shipment.expectedAt) private var shipments: [Shipment]

    var body: some View {
        let day = days.filter { $0.closedAt == nil }.max { $0.createdAt < $1.createdAt }
        let action = WorkState(hasShop: dispatcher.shop != nil, day: day, orders: orders, shipments: shipments).next
        VStack(alignment: .leading, spacing: Metrics.spacingM) {
            if days.allSatisfy({ $0.startedAt == nil }), !dispatcher.isDemo {
                Text("С чего начать").font(Typography.title).foregroundStyle(Theme.textPrimary).accessibilityAddTraits(.isHeader)
                tick("Точка магазина на карте", isDone: dispatcher.shop != nil)
                tick("Первый заказ", isDone: !orders.isEmpty)
                tick("Первый маршрут", isDone: false)
                Text(action.detail).font(Typography.caption).foregroundStyle(Theme.textSecondary)
            } else {
                StepStrip(current: action.step)
                VStack(alignment: .leading, spacing: 2) {
                    Text(action.title).font(Typography.headline).foregroundStyle(Theme.textPrimary)
                    Text(action.detail).font(Typography.caption).foregroundStyle(Theme.textSecondary)
                }
                .accessibilityElement(children: .combine)
            }
            Button { navigation.perform(action, orders: orders, shipments: shipments) } label: { Label(action.button, systemImage: action.symbol) }
                .buttonStyle(.filled(action.kind))
        }
        .card()
    }

    private func tick(_ title: String, isDone: Bool) -> some View {
        Label {
            Text(title).foregroundStyle(isDone ? Theme.textSecondary : Theme.textPrimary)
        } icon: {
            Image(systemName: isDone ? "checkmark.circle.fill" : "circle").foregroundStyle(isDone ? Theme.money : Theme.textSecondary)
        }
        .font(Typography.bodyStrong)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(isDone ? "Готово" : "Не готово")
    }
}

/// An empty screen says what it is for and how to fill it.
struct EmptyTab: View {
    let title: String
    let symbol: String
    let text: String
    let button: String
    let action: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: symbol)
        } description: {
            Text(text)
        } actions: {
            VStack(spacing: Metrics.spacingS) {
                Button(button, action: action).buttonStyle(.filled(.delivery))
                if !model.isDemo { ExampleButton() }
            }
            .frame(maxWidth: 280)
        }
    }
}

struct ExampleButton: View {
    var side = AppRole.seller
    @Environment(AppModel.self) private var model

    var body: some View {
        Button { model.openExample(as: side) } label: { Label("Посмотреть на примере", systemImage: "play.circle") }
            .font(Typography.bodyStrong)
            .foregroundStyle(Theme.delivery)
            .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
    }
}
