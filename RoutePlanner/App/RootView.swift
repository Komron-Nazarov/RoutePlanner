//
//  RootView.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import SwiftData
import RasonCore
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var showsSplash = true
    @State private var failure: String?

    var body: some View {
        ZStack {
            if let session = model.session {
                if model.isDemo, model.exampleSide == .client {
                    ClientExample().id(session.id)
                } else if model.isDemo || settings.role == .seller {
                    VStack(spacing: 0) {
                        if model.isDemo { ExampleBar() }
                        MainTabs(navigation: model.navigation)
                    }
                    .modelContainer(session.container)
                    .environment(session.dispatcher)
                    .environment(model.navigation)
                    .id(session.id)
                } else if settings.role == .client {
                    ClientHomeScreen()
                } else {
                    WelcomeScreen()
                }
            } else {
                ContentUnavailableView(
                    "Не удалось открыть данные", systemImage: "externaldrive.badge.exclamationmark",
                    description: Text("Перезапусти приложение. Если не поможет, проверь свободное место на iPhone.")
                )
            }
            if showsSplash {
                SplashView().transition(.opacity)
            }
        }
        .onOpenURL { url in
            if let code = TrackingLink.code(from: url) {
                model.openedCode = code
            } else {
                failure = "Ссылка неполная. Скопируйте всё сообщение от магазина и вставьте его в поле для кода."
            }
        }
        .fullScreenCover(item: openedCode) { OpenedOrder(code: $0) }
        .errorAlert($failure)
        .onChange(of: scenePhase) { if scenePhase == .active { model.publisher.retryNow() } }
        .task(id: [settings.shopName, settings.shopPhone, "\(settings.trackingDays)", "\(settings.sharesLocation)"]) {
            // Waits for the end of typing.
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { model.session?.dispatcher.publishTracking() }
        }
        .task {
            async let roads: Void = RoadStore.shared.warmUp()
            try? await Task.sleep(for: Motion.splash)
            withAnimation(reduceMotion ? nil : Motion.screen) { showsSplash = false }
            await roads
        }
    }

    /// Before the first choice the welcome screen offers to open the order itself.
    private var openedCode: Binding<TrackingCode?> {
        Binding(
            get: { model.isDemo || settings.role != nil ? model.openedCode : nil },
            set: { code in
                if code == nil, settings.role == .client, !model.isDemo { settings.lastCode = model.openedCode?.text }
                model.openedCode = code
            }
        )
    }
}

/// The tabs follow the working day from left to right.
struct MainTabs: View {
    @Bindable var navigation: SellerNavigation
    @Environment(AppSettings.self) private var settings

    var body: some View {
        TabView(selection: $navigation.tab) {
            ShipmentsScreen()
                .tabItem { Label("Поставки", systemImage: "shippingbox") }
                .tag(SellerNavigation.Tab.shipments)
            OrdersScreen()
                .tabItem { Label("Заказы", systemImage: "list.bullet") }
                .tag(SellerNavigation.Tab.orders)
            MapScreen()
                .tabItem { Label("Маршрут", systemImage: "map") }
                .tag(SellerNavigation.Tab.map)
            CashScreen()
                .tabItem { Label("Касса", systemImage: "banknote") }
                .tag(SellerNavigation.Tab.cash)
        }
        .sheet(item: $navigation.sheet) { content($0) }
    }

    @ViewBuilder private func content(_ sheet: SellerNavigation.Sheet) -> some View {
        switch sheet {
        case .shop:
            NavigationStack {
                PointPicker(title: "Магазин", start: settings.shop) { settings.shop = $0 }
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Отмена") { navigation.sheet = nil } } }
            }
        case .newOrder: NewOrderScreen(shipment: nil)
        case .newShipment: ShipmentForm(shipment: nil)
        case .receive(let shipment): NavigationStack { ShipmentScreen(shipment: shipment).toolbar { CloseButton() } }
        case .order(let order): NavigationStack { OrderScreen(order: order).toolbar { CloseButton() } }
        }
    }
}

struct SplashView: View {
    var body: some View {
        VStack(spacing: Metrics.spacingS) {
            AppMark(size: Metrics.splashIcon).padding(.bottom, Metrics.spacingM)
            Text(AppInfo.displayName)
                .font(Typography.appName)
                .foregroundStyle(Theme.textPrimary)
            Text(AppInfo.signature)
                .font(Typography.signature)
                .foregroundStyle(Theme.textSecondary)
        }
        .multilineTextAlignment(.center)
        .padding(Metrics.spacingL)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background.ignoresSafeArea())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(AppInfo.displayName), \(AppInfo.signature)")
    }
}

struct AppMark: View {
    let size: CGFloat

    var body: some View {
        Image(.appMark)
            .resizable()
            .frame(width: size, height: size)
            .clipShape(.rect(cornerRadius: size * 0.225))
            .accessibilityHidden(true)
    }
}
