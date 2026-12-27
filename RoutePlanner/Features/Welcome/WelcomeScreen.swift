//
//  WelcomeScreen.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import SwiftUI

struct WelcomeScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @State private var document: LegalDocument?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.spacingXL) {
                AppMark(size: 84)
                Text("От коробки в карго до денег в кассе")
                    .font(.largeTitle.bold())
                    .foregroundStyle(Theme.textPrimary)
                VStack(alignment: .leading, spacing: Metrics.spacingL) {
                    step("shippingbox.fill", Theme.pickup, Theme.onPickup, "Прими партию", "Отметь, что приехало, а что нет")
                    step("map.fill", Theme.delivery, Theme.onAccent, "Построй маршрут", "По дорогам Душанбе, без интернета")
                    step("banknote.fill", Theme.money, Theme.onAccent, "Сверь кассу", "Вечером видно, сходятся ли деньги")
                }
                .card()
                Label("Заказы и телефоны клиентов хранятся только на этом iPhone.", systemImage: "lock.fill")
                    .font(Typography.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(Metrics.spacingL)
            .readableWidth()
        }
        .screenBackground()
        .bottomActions {
            VStack(spacing: Metrics.spacingM) {
                Button("Начать работу") { settings.hasAcceptedTerms = true }
                    .buttonStyle(.filled(.delivery))
                Button("Посмотреть на примере") {
                    model.open(demo: true)
                    settings.hasAcceptedTerms = true
                }
                .buttonStyle(.filled(.soft))
                VStack(spacing: 0) {
                    Text("Продолжая, ты принимаешь условия").foregroundStyle(Theme.textSecondary)
                    HStack(spacing: Metrics.spacingL) {
                        Button("Соглашение") { document = .terms }.frame(minHeight: Metrics.minTapTarget)
                        Button("Конфиденциальность") { document = .privacy }.frame(minHeight: Metrics.minTapTarget)
                    }
                }
                .font(Typography.small)
            }
        }
        .sheet(item: $document) { document in
            NavigationStack { LegalScreen(document: document).toolbar { CloseButton() } }
        }
    }

    private func step(_ symbol: String, _ fill: Color, _ ink: Color, _ title: String, _ text: String) -> some View {
        HStack(spacing: Metrics.spacingM) {
            SquareIcon(symbol: symbol, fill: fill, ink: ink, size: Metrics.bigBadge)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Typography.headline).foregroundStyle(Theme.textPrimary)
                Text(text).font(Typography.caption).foregroundStyle(Theme.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct CloseButton: ToolbarContent {
    @Environment(\.dismiss) private var dismiss

    var body: some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) {
            Button("Готово") { dismiss() }
        }
    }
}
