//
//  RouteActivityWidget.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import ActivityKit
import SwiftUI
import WidgetKit

@main
struct RouteActivityBundle: WidgetBundle {
    var body: some Widget {
        RouteActivityWidget()
    }
}

struct RouteActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DeliveryAttributes.self) { context in
            LockScreenView(state: context.state)
                .padding(Metrics.spacingL)
                .activityBackgroundTint(Theme.surface)
                .activitySystemActionForegroundColor(Theme.textPrimary)
        } dynamicIsland: { context in
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { StateIcon(kind: state.kind, size: 40) }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(state.sum).font(Typography.sum)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(state.title).font(Typography.headline).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) { StepsLine(state: state) }
            } compactLeading: {
                StateIcon(kind: state.kind, size: 24)
            } compactTrailing: {
                Text("\(state.number)/\(state.total)").font(Typography.badge)
            } minimal: {
                Text("\(state.number)").font(Typography.badge)
            }
        }
    }
}

private struct LockScreenView: View {
    let state: DeliveryAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.spacingM) {
            HStack(spacing: Metrics.spacingM) {
                StateIcon(kind: state.kind, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.title).font(Typography.headline).foregroundStyle(Theme.textPrimary).lineLimit(1)
                    Text(state.hasArrived ? "На месте" : "Около \(state.arrival.formatted(date: .omitted, time: .shortened))")
                        .font(Typography.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text(state.sum).font(Typography.sum).foregroundStyle(Theme.textPrimary)
                    Text("сомони").font(Typography.small).foregroundStyle(Theme.textSecondary)
                }
            }
            StepsLine(state: state)
        }
    }
}

private struct StepsLine: View {
    let state: DeliveryAttributes.ContentState

    var body: some View {
        HStack(spacing: Metrics.spacingM) {
            ProgressView(value: Double(state.number - 1), total: Double(max(state.total, 1))).tint(Theme.money)
            Text("Точка \(state.number) из \(state.total)").font(Typography.small.monospacedDigit()).foregroundStyle(Theme.textSecondary)
        }
    }
}

private struct StateIcon: View {
    let kind: DeliveryAttributes.ContentState.Kind
    let size: CGFloat

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.45, weight: .bold))
            .foregroundStyle(kind == .pickup ? Theme.onPickup : Theme.onAccent)
            .frame(width: size, height: size)
            .background(color, in: .rect(cornerRadius: kind == .delivery ? size / 2 : size * 0.3))
            .accessibilityHidden(true)
    }

    private var symbol: String {
        switch kind {
        case .pickup: "shippingbox.fill"
        case .delivery: "house.fill"
        case .dropOff: "banknote.fill"
        }
    }

    private var color: Color {
        switch kind {
        case .pickup: Theme.pickup
        case .delivery: Theme.delivery
        case .dropOff: Theme.money
        }
    }
}
