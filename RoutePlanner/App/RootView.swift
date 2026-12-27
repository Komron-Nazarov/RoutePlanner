//
//  RootView.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import SwiftData
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsSplash = true

    var body: some View {
        ZStack {
            if let session = model.session {
                if settings.hasAcceptedTerms {
                    MainTabs()
                        .modelContainer(session.container)
                        .environment(session.dispatcher)
                        .id(session.id)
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
        .task {
            async let roads: Void = RoadStore.shared.warmUp()
            try? await Task.sleep(for: Motion.splash)
            withAnimation(reduceMotion ? nil : Motion.screen) { showsSplash = false }
            await roads
        }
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
