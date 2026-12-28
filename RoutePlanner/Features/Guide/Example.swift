//
//  Example.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 28/12/26.
//

import RasonCore
import SwiftUI

/// Stands above every screen of the example, so it cannot be taken for real orders.
struct ExampleBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: Metrics.spacingS) {
            Text("Пример, данные вымышленные")
                .font(Typography.captionStrong)
                .foregroundStyle(Theme.background)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Spacer(minLength: Metrics.spacingS)
            Button { model.leaveExample() } label: {
                Text("Выйти")
                    .font(Typography.captionStrong)
                    .fixedSize()
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.horizontal, Metrics.spacingM)
                    .frame(minHeight: 30)
                    .background(Theme.background, in: .capsule)
                    .frame(minHeight: Metrics.minTapTarget)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Выйти из примера")
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(.horizontal, Metrics.spacingL)
        .background(Theme.textPrimary.ignoresSafeArea(edges: .top))
    }
}

/// The example for a client: the seller's day starts by itself.
struct ClientExample: View {
    @Environment(AppModel.self) private var model
    @State private var watched: ShopOrder?

    var body: some View {
        Group {
            if let watched, let code = watched.trackingCode.flatMap({ TrackingCode($0) }) {
                ClientEyes(order: watched, code: code, isAlone: true)
            } else {
                VStack(spacing: 0) {
                    ExampleBar()
                    ProgressView("Готовим пример").frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .screenBackground()
            }
        }
        .task {
            guard watched == nil, let dispatcher = model.session?.dispatcher else { return }
            try? await dispatcher.buildRoute()
            dispatcher.start(float: Money(somoni: 500))
            watched = dispatcher.today?.clientToWatch
        }
    }
}

extension WorkDay {
    /// The one after the next stop shows more: the queue, the way and the delivery.
    var clientToWatch: ShopOrder? {
        let clients = ahead.compactMap(\.order).filter { $0.trackingCode != nil }
        return clients.dropFirst().first ?? clients.first
    }
}

/// Short words next to the real button. Each is shown once, only in the example.
enum ExampleHint: String, CaseIterable {
    case receive, build, start, pay, cash

    var text: String {
        switch self {
        case .receive: "Карго привезло посылки. Прими партию: отметь, что приехало."
        case .build: "Приложение само найдёт короткий порядок точек."
        case .start: "Посмотри порядок и выезжай."
        case .pay: "Отметь, как заплатил клиент. Курьер поедет дальше сам."
        case .cash: "Все точки пройдены. Проверь, сошлись ли деньги."
        }
    }

    /// The first moment that fits, if it was not shown before.
    static func current(next: NextAction, isAtStop: Bool, stop: StopKind?, seen: Set<String>) -> ExampleHint? {
        let hint: ExampleHint? = switch next {
        case .receive: .receive
        case .buildRoute: .build
        case .start: .start
        case .drive: isAtStop && stop == .delivery ? .pay : nil
        case .countCash: isAtStop ? .cash : nil
        default: nil
        }
        return hint.flatMap { seen.contains($0.rawValue) ? nil : $0 }
    }
}

struct HintBubble: View {
    let hint: ExampleHint
    @Environment(AppSettings.self) private var settings

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(hint.text).font(Typography.captionStrong).fixedSize(horizontal: false, vertical: true)
            Button { settings.seenHints = Set(ExampleHint.allCases.map(\.rawValue)) } label: {
                Text("Без подсказок").font(Typography.small).underline().frame(minHeight: 36).contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(Theme.background)
        .padding(.horizontal, Metrics.spacingM)
        .padding(.top, Metrics.spacingM)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.textPrimary, in: .rect(cornerRadius: 14))
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.textPrimary).frame(width: 14, height: 14).rotationEffect(.degrees(45))
                .offset(y: 5)
                .accessibilityHidden(true)
        }
        .transition(.opacity)
    }
}
