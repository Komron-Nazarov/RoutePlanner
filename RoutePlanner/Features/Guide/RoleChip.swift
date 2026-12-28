//
//  RoleChip.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 28/12/26.
//

import RasonCore
import SwiftUI

extension AppRole {
    var title: String { self == .seller ? "Продавец" : "Клиент" }
    var symbol: String { self == .seller ? "shippingbox.fill" : "house.fill" }
    var fill: Color { self == .seller ? Theme.delivery : Theme.pickup }
    var ink: Color { self == .seller ? Theme.onAccent : Theme.onPickup }
    var detail: String {
        self == .seller ? "Веду заказы, маршрут и кассу" : "Есть код от магазина, хочу видеть, где курьер"
    }
}

/// Stands in the same corner of every main screen: who I am now and how to change it.
struct RoleChip: View {
    let role: AppRole
    @State private var isOpen = false

    var body: some View {
        Button { isOpen = true } label: {
            HStack(spacing: Metrics.spacingXS) {
                Image(systemName: role.symbol)
                Text(role.title)
                Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold))
            }
            .font(Typography.captionStrong)
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(role.ink)
            .padding(.horizontal, Metrics.spacingM)
            .frame(minHeight: 36)
            .background(role.fill, in: .capsule)
            .frame(minHeight: Metrics.minTapTarget)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityLabel("Сейчас: \(role.title)")
        .accessibilityHint("Сменить роль, открыть пример или настройки")
        .sheet(isPresented: $isOpen) { RoleSheet(role: role) }
    }
}

/// Only says whose screen it is.
struct RoleTag: View {
    let role: AppRole

    var body: some View {
        Label(role.title, systemImage: role.symbol)
            .labelStyle(.titleAndIcon)
            .font(Typography.captionStrong)
            .fixedSize()
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, Metrics.spacingS)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .accessibilityLabel("Экран клиента")
    }
}

struct RoleToolbarItem: ToolbarContent {
    let role: AppRole

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) { RoleChip(role: role) }
            .withoutGlass()
    }
}

extension ToolbarContent {
    /// The chip has its own color, the glass behind it is not needed.
    @ToolbarContentBuilder func withoutGlass() -> some ToolbarContent {
        if #available(iOS 26, *) { sharedBackgroundVisibility(.hidden) } else { self }
    }
}

/// One place for everything about who uses the app.
struct RoleSheet: View {
    let role: AppRole
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    private var isRouteGoing: Bool { model.session?.dispatcher.today?.isDriving == true }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Metrics.spacingM) {
                    if model.isDemo {
                        Text("Сейчас открыт пример с вымышленными заказами. Твои данные не тронуты.")
                            .font(Typography.body)
                            .foregroundStyle(Theme.textPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button { leave { model.leaveExample() } } label: { Label("Выйти из примера", systemImage: "xmark") }
                            .buttonStyle(.filled(.dark))
                        Button { leave { model.openExample(as: role) } } label: { Label("Начать пример сначала", systemImage: "arrow.counterclockwise") }
                            .buttonStyle(.filled(.soft))
                    } else {
                        row(.seller)
                        row(.client)
                        Button { leave { model.openExample(as: role) } } label: { Label("Посмотреть на примере", systemImage: "play.circle") }
                            .buttonStyle(.filled(.soft))
                    }
                    NavigationLink {
                        if role == .seller { SettingsScreen() } else { AboutScreen() }
                    } label: {
                        Label(role == .seller ? "Настройки" : "О приложении", systemImage: role == .seller ? "gearshape" : "info.circle")
                    }
                    .buttonStyle(.filled(.soft))
                }
                .padding(Metrics.spacingL)
                .readableWidth()
            }
            .screenBackground()
            .navigationTitle(model.isDemo ? "Пример" : "Роль в приложении")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { CloseButton() }
        }
        .presentationDetents([.medium, .large])
    }

    private func row(_ item: AppRole) -> some View {
        Button {
            leave { if item != role { settings.role = item } }
        } label: {
            HStack(spacing: Metrics.spacingM) {
                SquareIcon(symbol: item.symbol, fill: item.fill, ink: item.ink, size: Metrics.bigBadge)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title).font(Typography.headline).foregroundStyle(Theme.textPrimary)
                    Text(item == .seller && isRouteGoing ? "Маршрут идёт и никуда не денется" : item.detail)
                        .font(Typography.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                if item == role { Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(Theme.money) }
            }
            .card()
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(item == role ? [.isButton, .isSelected] : .isButton)
    }

    /// The screens below change, so the sheet goes first.
    private func leave(_ change: @escaping () -> Void) {
        dismiss()
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            change()
        }
    }
}

/// Settings of a client: there is little to set.
struct AboutScreen: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        Form {
            Section("Оформление") {
                Picker("Тема", selection: $settings.theme) {
                    ForEach(AppTheme.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            }
            AboutSection()
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("О приложении")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct AboutSection: View {
    var body: some View {
        Section("О приложении") {
            ForEach(LegalDocument.allCases) { document in
                NavigationLink(document.title) { LegalScreen(document: document) }
            }
            Link("Написать разработчику", destination: AppInfo.contact)
            LabeledContent("Версия", value: AppInfo.version)
            Text(AppInfo.signature).foregroundStyle(Theme.textSecondary)
        }
    }
}
