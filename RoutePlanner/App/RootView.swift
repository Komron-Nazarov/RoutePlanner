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
                if model.isDemo || settings.role == .seller {
                    MainTabs()
                        .modelContainer(session.container)
                        .environment(session.dispatcher)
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

struct MainTabs: View {
    enum Tab { case shipments, map, orders }

    @State private var tab = Tab.map

    var body: some View {
        TabView(selection: $tab) {
            ShipmentsScreen(openMap: { tab = .map })
                .tabItem { Label("Поставки", systemImage: "shippingbox") }
                .tag(Tab.shipments)
            MapScreen(openOrders: { tab = .orders }, openShipments: { tab = .shipments })
                .tabItem { Label("Карта", systemImage: "map") }
                .tag(Tab.map)
            OrdersScreen(openMap: { tab = .map })
                .tabItem { Label("Заказы", systemImage: "list.bullet") }
                .tag(Tab.orders)
        }
    }
}

struct SplashView: View {
    var body: some View {
        VStack(spacing: Metrics.spacingXL) {
            AppMark(size: Metrics.splashIcon)
            Text(AppInfo.signature)
                .font(Typography.signature)
                .foregroundStyle(Theme.textSecondary)
        }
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
