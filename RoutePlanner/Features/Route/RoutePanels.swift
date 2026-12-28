//
//  RoutePanels.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import RasonCore
import SwiftUI

struct IdlePanel: View {
    let toReceive: Shipment?
    let readyCount: Int
    let receive: (Shipment) -> Void
    let build: () -> Void
    let openShipments: () -> Void
    let openOrders: () -> Void

    @Environment(Dispatcher.self) private var dispatcher
    @State private var isPickingShop = false
    @Environment(AppSettings.self) private var settings

    var body: some View {
        if dispatcher.shop == nil {
            message("Где твой магазин?", "Отсюда начнётся маршрут, сюда вернутся деньги.")
            Button { isPickingShop = true } label: { Label("Поставить точку магазина", systemImage: "mappin") }
                .buttonStyle(.filled(.money))
                .sheet(isPresented: $isPickingShop) {
                    NavigationStack {
                        PointPicker(title: "Магазин", start: nil) { settings.shop = $0 }
                            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Отмена") { isPickingShop = false } } }
                    }
                }
        } else if toReceive == nil, readyCount == 0 {
            message("Везти пока нечего", "Готовые заказы с точкой на карте появятся здесь.")
            HStack(spacing: Metrics.spacingM) {
                Button("Поставки", action: openShipments).buttonStyle(.filled(.soft))
                Button("Заказы", action: openOrders).buttonStyle(.filled(.delivery))
            }
        } else {
            HStack(spacing: Metrics.spacingM) {
                if let toReceive { tile(.pickup, toReceive.orders.count, "Посылок в партии") }
                tile(.delivery, readyCount, "Готово к доставке")
            }
            if let toReceive {
                Button { receive(toReceive) } label: { Label("Принять партию", systemImage: "shippingbox.fill") }
                    .buttonStyle(.filled(.pickup))
            }
            if readyCount > 0 {
                Button(action: build) {
                    if dispatcher.isPlanning {
                        ProgressView().tint(Theme.onAccent)
                    } else {
                        Label("Построить маршрут", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                    }
                }
                .buttonStyle(.filled(toReceive == nil ? .delivery : .soft))
                .disabled(dispatcher.isPlanning)
            }
        }
    }

    private func message(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: Metrics.spacingXS) {
            Text(title).font(Typography.title).foregroundStyle(Theme.textPrimary)
            Text(text).font(Typography.caption).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func tile(_ kind: StopKind, _ count: Int, _ title: String) -> some View {
        HStack(spacing: Metrics.spacingS) {
            StopBadge(kind: kind)
            Text(count, format: .number).font(Typography.title.monospacedDigit()).foregroundStyle(Theme.textPrimary)
            Text(title).font(Typography.small).foregroundStyle(Theme.textSecondary)
            Spacer(minLength: 0)
        }
        .padding(Metrics.spacingM)
        .frame(maxWidth: .infinity)
        .background(Theme.surfaceSecondary, in: .rect(cornerRadius: Metrics.radiusM))
        .accessibilityElement(children: .combine)
    }
}

struct DraftPanel: View {
    let day: WorkDay
    @Binding var isExpanded: Bool
    let look: (RouteStop) -> Void
    let start: () -> Void

    @Environment(Dispatcher.self) private var dispatcher
    @Environment(AppSettings.self) private var settings

    private var plan: RoutePlan { RoutePlan(order: [], before: day.metresBefore, after: day.metresAfter) }

    var body: some View {
        PanelHandle(isExpanded: $isExpanded)
        Grid(horizontalSpacing: Metrics.spacingM, verticalSpacing: Metrics.spacingS) {
            GridRow {
                ProgressLine(part: 1, color: Theme.done)
                Text(Format.kilometres(day.metresBefore)).strikethrough().foregroundStyle(Theme.textSecondary)
                    .gridColumnAlignment(.trailing)
            }
            GridRow {
                ProgressLine(part: day.metresBefore > 0 ? day.metresAfter / day.metresBefore : 1)
                Text(Format.kilometres(day.metresAfter)).font(Typography.title).foregroundStyle(Theme.textPrimary)
            }
        }
        .font(Typography.bodyStrong.monospacedDigit())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Маршрут \(Format.kilometres(day.metresAfter)), по списку было бы \(Format.kilometres(day.metresBefore))")
        ViewThatFits(in: .horizontal) {
            HStack {
                length
                Spacer(minLength: Metrics.spacingS)
                saved
            }
            VStack(alignment: .leading, spacing: Metrics.spacingXS) {
                length
                saved
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        if isExpanded { StopList(day: day, look: look) }
        HStack(spacing: Metrics.spacingM) {
            ShareLink(item: Messages.route(day.route) { dispatcher.sum(at: $0, in: day) }) {
                Label("Отправить курьеру", systemImage: "square.and.arrow.up").labelStyle(.iconOnly)
            }
            .buttonStyle(.filled(.soft))
            .frame(width: Metrics.buttonHeight)
            Button(action: start) { Label("Поехали", systemImage: "play.fill") }.buttonStyle(.filled(.delivery))
        }
    }

    private var length: some View {
        Text(Format.stops(day.route.count) + (seconds > 0 ? ", около \(Format.duration(seconds))" : ""))
            .font(Typography.caption)
            .foregroundStyle(Theme.textSecondary)
    }

    private var saved: some View {
        Text(plan.savedPercent > 0 ? "на \(plan.savedPercent)% короче, чем по списку" : "порядок уже короткий")
            .font(Typography.captionStrong)
            .foregroundStyle(Theme.money)
    }

    private var seconds: Double {
        let now = Date.now
        return settings.schedule.arrivals(legs: dispatcher.legs.map(\.length), from: now).last?.timeIntervalSince(now) ?? 0
    }
}

struct StopPanel: View {
    let day: WorkDay
    let metresLeft: Double?
    @Binding var isExpanded: Bool
    let look: (RouteStop) -> Void
    let arrive: () -> Void
    let count: () -> Void

    @Environment(Dispatcher.self) private var dispatcher
    @Environment(AppSettings.self) private var settings
    @Environment(\.openURL) private var openURL
    @State private var isPickingUp = false
    @State private var isChoosingNavigator = false
    @State private var isBusy = false

    var body: some View {
        if let stop = day.nextStop {
            PanelHandle(isExpanded: $isExpanded)
            header(stop)
            if isExpanded { StopList(day: day, look: look) }
            if day.isAtStop { actions(stop) } else { road(stop) }
        }
    }

    private func header(_ stop: RouteStop) -> some View {
        let sum = dispatcher.sum(at: stop, in: day)
        return HStack(spacing: Metrics.spacingM) {
            StopBadge(kind: stop.kind, size: Metrics.bigBadge)
            VStack(alignment: .leading, spacing: 2) {
                Text(stop.title).font(Typography.headline).foregroundStyle(Theme.textPrimary)
                Text(details(stop)).font(Typography.caption).foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: Metrics.spacingS)
            VStack(alignment: .trailing, spacing: 0) {
                Text(stop.kind == .delivery ? sum.signedText : sum.text)
                    .font(Typography.bigSum)
                    .foregroundStyle(stop.kind == .pickup ? Theme.pickupText : Theme.money)
                Text("сомони").font(Typography.small).foregroundStyle(Theme.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func details(_ stop: RouteStop) -> String {
        switch stop.kind {
        case .pickup: "Забрать \(Format.boxes(stop.shipment?.waitingAtDepot.count ?? 0))"
        case .delivery: stop.order.map { [$0.displayName == stop.title ? "" : $0.displayName, Format.phone($0.phone)].filter { !$0.isEmpty }.joined(separator: ", ") } ?? ""
        case .dropOff: "Сдать наличные"
        }
    }

    private func road(_ stop: RouteStop) -> some View {
        let length = dispatcher.legs.first?.length ?? 0
        let arrival = dispatcher.arrivals()[stop.id] ?? .now
        return VStack(spacing: Metrics.spacingM) {
            if dispatcher.isDemo { ProgressLine(part: length > 0 ? 1 - (metresLeft ?? length) / length : 0) }
            HStack {
                Text(Format.kilometres(metresLeft ?? length))
                Spacer()
                Text("около \(Format.time(arrival))")
            }
            .font(Typography.bodyStrong.monospacedDigit())
            .foregroundStyle(Theme.textPrimary)
            HStack(spacing: Metrics.spacingS) {
                if let order = stop.order {
                    if let url = order.phoneURL {
                        small("Позвонить клиенту", "phone.fill") { openURL(url) }
                    }
                    ShareLink(item: Messages.client(order: order, arrival: arrival, shopName: settings.shopName)) {
                        Label("Сообщить время клиенту", systemImage: "paperplane.fill").labelStyle(.iconOnly)
                    }
                    .buttonStyle(.filled(.soft))
                    .frame(width: Metrics.buttonHeight)
                }
                small("Открыть в навигаторе", "arrow.triangle.turn.up.right.diamond.fill") { isChoosingNavigator = true }
                Button(action: arrive) { Text("Я на месте") }.buttonStyle(.filled(.dark))
            }
        }
        .confirmationDialog("Чем вести по дороге?", isPresented: $isChoosingNavigator, titleVisibility: .visible) {
            ForEach(Navigator.allCases) { navigator in
                if let url = navigator.url(to: stop.coordinate), UIApplication.shared.canOpenURL(url) {
                    Button(navigator.title) { openURL(url) }
                }
            }
        }
    }

    private func small(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Label(title, systemImage: symbol).labelStyle(.iconOnly) }
            .buttonStyle(.filled(.soft))
            .frame(width: Metrics.buttonHeight)
    }

    @ViewBuilder private func actions(_ stop: RouteStop) -> some View {
        switch stop.kind {
        case .pickup:
            Button { isPickingUp = true } label: { Label("Проверить и забрать", systemImage: "shippingbox.fill") }
                .buttonStyle(.filled(.pickup))
                .sheet(isPresented: $isPickingUp) {
                    if let shipment = stop.shipment { PickupSheet(shipment: shipment) }
                }
        case .delivery:
            VStack(spacing: Metrics.spacingS) {
                HStack(spacing: Metrics.spacingS) {
                    act("Наличные", "banknote.fill", .money, height: Metrics.workButtonHeight) { await dispatcher.deliver(paidBy: .cash) }
                    act("Перевод", "iphone", .delivery, height: Metrics.workButtonHeight) { await dispatcher.deliver(paidBy: .transfer) }
                }
                HStack(spacing: Metrics.spacingS) {
                    act("Позже", "clock.arrow.circlepath", .soft) { await dispatcher.postpone() }
                        .disabled(day.ahead.count < 3)
                    act("Отказ", "xmark", .softDanger) { await dispatcher.refuse() }
                }
            }
            .disabled(isBusy)
        case .dropOff:
            Button(action: count) { Label("Пересчитать деньги", systemImage: "banknote.fill") }.buttonStyle(.filled(.money))
        }
    }

    /// Two quick taps must not close two orders.
    private func act(
        _ title: String, _ symbol: String, _ kind: FilledButtonStyle.Kind, height: CGFloat = Metrics.buttonHeight,
        action: @escaping () async -> Void
    ) -> some View {
        Button {
            guard !isBusy else { return }
            isBusy = true
            Task {
                await action()
                isBusy = false
            }
        } label: {
            Label(title, systemImage: symbol)
        }
        .buttonStyle(.filled(kind, height: height))
    }
}

struct PanelHandle: View {
    @Binding var isExpanded: Bool

    var body: some View {
        Button {
            isExpanded.toggle()
        } label: {
            Capsule().fill(Theme.separator).frame(width: 42, height: 5)
                .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.vertical, -Metrics.spacingL)
        .simultaneousGesture(DragGesture(minimumDistance: 12).onEnded { isExpanded = $0.translation.height < 0 })
        .accessibilityLabel(isExpanded ? "Скрыть список точек" : "Показать список точек")
    }
}

struct StopList: View {
    let day: WorkDay
    let look: (RouteStop) -> Void
    @Environment(Dispatcher.self) private var dispatcher

    var body: some View {
        let arrivals = dispatcher.arrivals()
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(Array(day.route.enumerated()), id: \.element.id) { index, stop in
                    Button { look(stop) } label: { row(stop, number: index + 1, arrival: arrivals[stop.id]) }.buttonStyle(.plain)
                    Divider()
                }
            }
        }
        .frame(maxHeight: 280)
    }

    private func row(_ stop: RouteStop, number: Int, arrival: Date?) -> some View {
        HStack(spacing: Metrics.spacingM) {
            if stop.finishedAt != nil {
                SquareIcon(
                    symbol: stop.order?.delivery == .refused ? "xmark" : "checkmark",
                    fill: stop.order?.delivery == .refused ? Theme.danger : Theme.done, ink: .white, size: 32
                )
            } else {
                StopBadge(kind: stop.kind, number: stop.kind == .delivery ? number : nil, size: 32)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(stop.title).font(Typography.captionStrong).foregroundStyle(Theme.textPrimary)
                if let order = stop.order, !order.landmark.isEmpty {
                    Text(order.displayName).font(Typography.small).foregroundStyle(Theme.textSecondary)
                }
            }
            Spacer(minLength: Metrics.spacingS)
            VStack(alignment: .trailing, spacing: 0) {
                if stop.kind != .dropOff {
                    Text(dispatcher.sum(at: stop, in: day).text).font(Typography.captionStrong.monospacedDigit()).foregroundStyle(Theme.textPrimary)
                }
                if let arrival { Text(Format.time(arrival)).font(Typography.small.monospacedDigit()).foregroundStyle(Theme.textSecondary) }
            }
        }
        .frame(minHeight: 52)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Показать на карте")
    }
}

struct StartDaySheet: View {
    let start: (Money) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(Dispatcher.self) private var dispatcher
    @Environment(AppSettings.self) private var settings
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var float: Money?

    private var asksForLocation: Bool { !dispatcher.isDemo && dispatcher.publisher?.isOn == true }

    var body: some View {
        @Bindable var settings = settings
        NavigationStack {
            VStack(alignment: .leading, spacing: Metrics.spacingM) {
                Text("Сколько наличных берёшь с собой на размен и оплату карго?")
                    .font(Typography.body)
                    .foregroundStyle(Theme.textPrimary)
                MoneyField(title: "Размен", money: $float)
                    .padding(Metrics.spacingL)
                    .background(Theme.surfaceSecondary, in: .rect(cornerRadius: Metrics.radiusM))
                if asksForLocation {
                    Toggle(isOn: $settings.sharesLocation) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Показывать клиентам машину").font(Typography.bodyStrong).foregroundStyle(Theme.textPrimary)
                            Text("iPhone спросит геопозицию. Её видят только клиенты с заказом в пути, до конца маршрута.")
                                .font(Typography.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
                Spacer(minLength: 0)
                Button {
                    dismiss()
                    start(float ?? .zero)
                } label: {
                    Label("Поехали", systemImage: "play.fill")
                }
                .buttonStyle(.filled(.delivery))
            }
            .padding(Metrics.spacingL)
            .navigationTitle("Размен")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } } }
        }
        .presentationDetents(textSize.isAccessibilitySize ? [.large] : [.height(asksForLocation ? 410 : 300), .large])
        .presentationBackground(Theme.surface)
        .onAppear { if dispatcher.isDemo { float = Money(somoni: 500) } }
    }
}

struct PickupSheet: View {
    let shipment: Shipment
    @Environment(Dispatcher.self) private var dispatcher
    @Environment(\.dismiss) private var dismiss
    @State private var marks: [UUID: ReceiptMark] = [:]
    @State private var paid: Money?
    @State private var method = PaymentMethod.cash

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.spacingL) {
                    ReceivingBoard(orders: shipment.waitingAtDepot, marks: $marks)
                    VStack(alignment: .leading, spacing: Metrics.spacingM) {
                        Text("Оплата карго").font(Typography.headline).foregroundStyle(Theme.textPrimary)
                        MoneyField(title: "Сколько заплатил", money: $paid)
                        Picker("Чем заплатил", selection: $method) {
                            Text("Наличные").tag(PaymentMethod.cash)
                            Text("Перевод").tag(PaymentMethod.transfer)
                        }
                        .pickerStyle(.segmented)
                    }
                    .card()
                }
                .padding(Metrics.spacingL)
                .readableWidth()
            }
            .screenBackground()
            .navigationTitle("Проверь коробки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } } }
            .bottomActions {
                Button {
                    dismiss()
                    Task { await dispatcher.pickUp(marks: marks, paid: paid ?? .zero, method: method) }
                } label: {
                    Label("Забрал: \(marks.values.filter { $0 == .arrived }.count)", systemImage: "checkmark")
                }
                .buttonStyle(.filled(.pickup))
            }
        }
        .onAppear {
            for order in shipment.waitingAtDepot { marks[order.id] = .arrived }
            paid = shipment.isFeePaid ? .zero : shipment.fee
        }
    }
}

extension ShopOrder {
    var phoneURL: URL? {
        let digits = phone.filter { $0.isNumber || $0 == "+" }
        return digits.count > 5 ? URL(string: "tel:\(digits)") : nil
    }
}
