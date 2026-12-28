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
            VStack(alignment: .leading, spacing: Metrics.spacingL) {
                HStack(spacing: Metrics.spacingM) {
                    AppMark(size: 52)
                    Text(AppInfo.displayName).font(Typography.title).foregroundStyle(Theme.textPrimary)
                }
                Text("Кто ты?")
                    .font(.largeTitle.bold())
                    .foregroundStyle(Theme.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                card(.seller, "Я продавец", AppRole.seller.detail)
                card(.client, "Я жду заказ", model.openedCode == nil ? AppRole.client.detail : "Откроется заказ из твоей ссылки")
                ExampleButton()
                VStack(spacing: 0) {
                    Text("Продолжая, ты принимаешь условия").foregroundStyle(Theme.textSecondary)
                    HStack(spacing: Metrics.spacingL) {
                        Button("Соглашение") { document = .terms }.frame(minHeight: Metrics.minTapTarget)
                        Button("Конфиденциальность") { document = .privacy }.frame(minHeight: Metrics.minTapTarget)
                    }
                }
                .font(Typography.small)
                .frame(maxWidth: .infinity)
            }
            .padding(Metrics.spacingL)
            .readableWidth()
        }
        .screenBackground()
        .sheet(item: $document) { document in
            NavigationStack { LegalScreen(document: document).toolbar { CloseButton() } }
        }
    }

    private func card(_ role: AppRole, _ title: String, _ text: String) -> some View {
        Button {
            settings.hasAcceptedTerms = true
            settings.role = role
        } label: {
            VStack(alignment: .leading, spacing: Metrics.spacingM) {
                HStack {
                    Image(systemName: role.symbol).font(.system(size: 44, weight: .bold))
                    Spacer()
                    Image(systemName: "chevron.right").font(.title2.bold())
                }
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Metrics.spacingXS) {
                    Text(title).font(Typography.screenTitle)
                    Text(text).font(Typography.body).multilineTextAlignment(.leading)
                }
            }
            .foregroundStyle(role.ink)
            .padding(Metrics.spacingXL)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(role.fill, in: .rect(cornerRadius: Metrics.radiusL))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

struct CloseButton: ToolbarContent {
    @Environment(\.dismiss) private var dismiss

    var body: some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) {
            Button("Закрыть") { dismiss() }
        }
    }
}
