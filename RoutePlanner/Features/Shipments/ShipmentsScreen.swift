//
//  ShipmentsScreen.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import RasonCore
import SwiftData
import SwiftUI

struct ShipmentsScreen: View {
    @Environment(SellerNavigation.self) private var navigation
    @Query(sort: \Shipment.expectedAt) private var shipments: [Shipment]

    private var open: [Shipment] { shipments.filter { $0.receivedAt == nil } }
    private var received: [Shipment] { shipments.filter { $0.receivedAt != nil }.reversed() }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Metrics.spacingM) {
                    if !shipments.isEmpty { NextStepCard() }
                    ForEach(open) { card($0) }
                    if !received.isEmpty {
                        Text("Принятые")
                            .font(Typography.headline)
                            .foregroundStyle(Theme.textSecondary)
                            .padding(.top, Metrics.spacingM)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(received) { card($0) }
                    }
                }
                .padding(Metrics.spacingL)
                .readableWidth()
            }
            .overlay {
                if shipments.isEmpty {
                    EmptyTab(
                        title: "Партий пока нет", symbol: "shippingbox",
                        text: "Партия это посылки, которые везёт карго. Если товар уже у тебя, она не нужна: добавь сразу заказ.",
                        button: "Добавить партию"
                    ) { navigation.sheet = .newShipment }
                }
            }
            .screenBackground()
            .navigationTitle("Поставки")
            .toolbar {
                RoleToolbarItem(role: .seller)
                ToolbarItem(placement: .primaryAction) {
                    Button("Новая партия", systemImage: "plus") { navigation.sheet = .newShipment }
                }
            }
            .navigationDestination(for: Shipment.self) { ShipmentScreen(shipment: $0) }
        }
    }

    private func card(_ shipment: Shipment) -> some View {
        NavigationLink(value: shipment) { ShipmentCard(shipment: shipment) }.buttonStyle(.plain)
    }
}

struct ShipmentCard: View {
    let shipment: Shipment

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.spacingM) {
            HStack {
                Text(shipment.origin).font(Typography.title).foregroundStyle(Theme.textPrimary)
                Spacer()
                Text(state.title)
                    .font(Typography.captionStrong)
                    .foregroundStyle(state.ink)
                    .padding(.horizontal, Metrics.spacingM)
                    .padding(.vertical, Metrics.spacingXS + 2)
                    .background(state.fill, in: .rect(cornerRadius: Metrics.radiusS))
            }
            FlightArc(color: state.fill, ink: state.ink, symbol: state.symbol, part: state.part)
            if !shipment.orders.isEmpty { marks }
            ViewThatFits(in: .horizontal) {
                HStack {
                    weight
                    Spacer(minLength: Metrics.spacingS)
                    fee
                    Spacer(minLength: Metrics.spacingS)
                    date
                }
                VStack(alignment: .leading, spacing: Metrics.spacingXS) {
                    weight
                    fee
                    date
                }
            }
            .font(Typography.bodyStrong.monospacedDigit())
            .foregroundStyle(Theme.textPrimary)
        }
        .card()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Партия: \(shipment.origin), \(state.title)")
        .accessibilityValue("\(Format.orders(shipment.orders.count)), карго \(shipment.fee.text) сомони, \(Format.day(shipment.expectedAt))")
        .accessibilityAddTraits(.isButton)
    }

    private var weight: some View { Text(shipment.weight.formatted(.number.precision(.fractionLength(0...1))) + " кг") }
    private var fee: some View { Text(shipment.fee.text + " сомони") }
    private var date: some View { Text(Format.day(shipment.expectedAt)) }

    private var marks: some View {
        HStack(spacing: Metrics.spacingXS) {
            ForEach(shipment.sortedOrders.prefix(10)) { order in
                if let mark = ReceiptMark(order.availability) {
                    MarkBadge(mark: mark, size: 22)
                } else {
                    RoundedRectangle(cornerRadius: 6).strokeBorder(state.fill, lineWidth: 2).frame(width: 22, height: 22)
                }
            }
            if shipment.orders.count > 10 {
                Text("+\(shipment.orders.count - 10)").font(Typography.captionStrong).foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private var state: (title: String, fill: Color, ink: Color, symbol: String, part: Double) {
        if shipment.receivedAt != nil { return ("Принята", Theme.money, Theme.onAccent, "checkmark", 1) }
        if shipment.hasArrived { return ("Прибыла", Theme.pickup, Theme.onPickup, "shippingbox.fill", 1) }
        return ("В пути", Theme.delivery, Theme.onAccent, "truck.box.fill", 0.5)
    }
}

/// Shows only the state: on the way or here. There is no tracking behind it.
private struct FlightArc: View {
    let color: Color
    let ink: Color
    let symbol: String
    let part: Double

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let arc = Path { path in
                path.move(to: CGPoint(x: 24, y: size.height - 24))
                path.addQuadCurve(to: CGPoint(x: size.width - 24, y: size.height - 24), control: CGPoint(x: size.width / 2, y: -16))
            }
            let place = arc.trimmedPath(from: 0, to: max(part, 0.01)).currentPoint ?? .zero
            arc.stroke(Theme.separator, style: StrokeStyle(lineWidth: 6, lineCap: .round))
            arc.trimmedPath(from: 0, to: part).stroke(color, style: StrokeStyle(lineWidth: 6, lineCap: .round))
            SquareIcon(symbol: symbol, fill: color, ink: ink, size: 48).position(place)
        }
        .frame(height: 88)
        .accessibilityHidden(true)
    }
}

struct ShipmentScreen: View {
    @Bindable var shipment: Shipment

    @Environment(Dispatcher.self) private var dispatcher
    @Environment(SellerNavigation.self) private var navigation
    @Environment(\.dismiss) private var dismiss
    @State private var marks: [UUID: ReceiptMark] = [:]
    @State private var isEditing = false
    @State private var isAddingOrder = false
    @State private var isDeleting = false

    private var orders: [ShopOrder] { shipment.sortedOrders }

    var body: some View {
        ScrollView {
            VStack(spacing: Metrics.spacingL) {
                if shipment.receivedAt == nil, shipment.hasArrived, !orders.isEmpty {
                    ReceivingBoard(orders: orders, marks: $marks)
                } else {
                    ShipmentCard(shipment: shipment)
                    ForEach(orders) { OrderRow(order: $0) }
                    if orders.isEmpty {
                        Text("Заказов в партии нет. Добавь их, чтобы отметить при приёмке.")
                            .font(Typography.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
            }
            .padding(Metrics.spacingL)
            .readableWidth()
        }
        .screenBackground()
        .navigationTitle(shipment.hasArrived && shipment.receivedAt == nil ? "Что приехало?" : shipment.origin)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            Menu("Действия", systemImage: "ellipsis.circle") {
                Button("Добавить заказ", systemImage: "plus") { isAddingOrder = true }
                Button("Изменить партию", systemImage: "pencil") { isEditing = true }
                Button("Удалить партию", systemImage: "trash", role: .destructive) { isDeleting = true }
                    .listItemTint(Theme.danger)
            }
        }
        .bottomActions { action }
        .sheet(isPresented: $isEditing) { ShipmentForm(shipment: shipment) }
        .sheet(isPresented: $isAddingOrder) { NewOrderScreen(shipment: shipment) }
        .confirmationDialog("Удалить партию? Её заказы останутся в списке.", isPresented: $isDeleting, titleVisibility: .visible) {
            Button("Удалить", role: .destructive) {
                dismiss()
                Task { await dispatcher.delete(shipment) }
            }
        }
        .onAppear {
            for order in orders { marks[order.id] = ReceiptMark(order.availability) }
        }
    }

    private func openRoute() {
        dismiss()
        navigation.tab = .map
    }

    @ViewBuilder private var action: some View {
        if shipment.receivedAt != nil {
            Button(action: openRoute) { Label("К маршруту", systemImage: "map") }.buttonStyle(.filled(.delivery))
        } else if !shipment.hasArrived {
            Button { shipment.hasArrived = true } label: { Label("Партия прибыла", systemImage: "shippingbox.fill") }
                .buttonStyle(.filled(.pickup))
        } else if orders.contains(where: { marks[$0.id] == nil }) {
            Button {
                withAnimation(Motion.stamp) {
                    for order in orders where marks[order.id] == nil { marks[order.id] = .arrived }
                }
            } label: {
                Label("Остальные приехали", systemImage: "checkmark")
            }
            .buttonStyle(.filled(.pickup))
        } else {
            Button {
                dispatcher.receive(shipment, marks: marks)
                openRoute()
            } label: {
                Label("Принять партию: \(Format.boxes(marks.values.filter { $0 == .arrived }.count))", systemImage: "checkmark")
            }
            .buttonStyle(.filled(.pickup))
        }
    }
}

struct ShipmentForm: View {
    let shipment: Shipment?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var origin = "Китай"
    @State private var weight: Double?
    @State private var fee: Money?
    @State private var expectedAt = Date.now
    @State private var depotName = ""
    @State private var depot: Coordinate?
    @State private var isFilled = false
    @Query(sort: \Shipment.expectedAt, order: .reverse) private var others: [Shipment]

    private static let origins = ["Китай", "Турция", "Узбекистан", "Россия", "ОАЭ"]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Откуда", text: $origin)
                    Menu("Выбрать страну") {
                        ForEach(Self.origins, id: \.self) { country in Button(country) { origin = country } }
                    }
                }
                Section {
                    HStack {
                        TextField("Вес", value: $weight, format: .number).keyboardType(.decimalPad)
                        Text("кг").foregroundStyle(Theme.textSecondary)
                    }
                    MoneyField(title: "Стоимость карго", money: $fee)
                    DatePicker("Ожидаю", selection: $expectedAt, displayedComponents: .date)
                }
                Section {
                    TextField("Название пункта карго", text: $depotName)
                    NavigationLink {
                        PointPicker(title: "Пункт карго", start: depot) { depot = $0 }
                    } label: {
                        PointLabel(isSet: depot != nil)
                    }
                } footer: {
                    Text("Без точки забор не попадёт в маршрут.")
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle(shipment == nil ? "Новая партия" : "Партия")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить", action: save).disabled(origin.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear(perform: fill)
        }
    }

    private func fill() {
        // Coming back from the map calls onAppear again.
        guard !isFilled else { return }
        isFilled = true
        if let shipment {
            origin = shipment.origin
            weight = shipment.weight
            fee = shipment.fee
            expectedAt = shipment.expectedAt
            depotName = shipment.depotName
            depot = shipment.depot
        } else if let last = others.first(where: { $0.depot != nil }) {
            // Shops usually stay with one cargo company.
            depotName = last.depotName
            depot = last.depot
        }
    }

    private func save() {
        let item = shipment ?? Shipment(origin: "", weight: 0, fee: .zero, expectedAt: .now, depotName: "", depot: nil)
        if shipment == nil { context.insert(item) }
        item.origin = origin.trimmingCharacters(in: .whitespaces)
        item.weight = max(0, weight ?? 0)
        item.fee = fee ?? .zero
        item.expectedAt = expectedAt
        item.depotName = depotName
        item.depot = depot
        try? context.save()
        dismiss()
    }
}

struct PointLabel: View {
    let isSet: Bool

    var body: some View {
        Label(isSet ? "Точка стоит, изменить" : "Поставить точку на карте", systemImage: isSet ? "mappin.circle.fill" : "mappin.circle")
            .foregroundStyle(isSet ? Theme.money : Theme.delivery)
    }
}
