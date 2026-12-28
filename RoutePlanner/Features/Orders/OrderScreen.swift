//
//  OrderScreen.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import RasonCore
import SwiftUI

struct OrderScreen: View {
    @Bindable var order: ShopOrder

    @Environment(Dispatcher.self) private var dispatcher
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var isDeleting = false
    @State private var isRefunding = false
    @State private var isDelivering = false
    @State private var isDeleted = false
    @State private var watched: TrackingCode?

    var body: some View {
        if isDeleted { Color.clear } else { form }
    }

    private var form: some View {
        Form {
            Section {
                LabeledContent("Статус", value: order.statusText)
                if let shipment = order.shipment { LabeledContent("Партия", value: shipment.origin) }
            }
            if let code = order.trackingCode.flatMap({ TrackingCode($0) }), let publisher = dispatcher.publisher, publisher.isOn {
                tracking(code, publisher)
            }
            Section("Клиент") {
                TextField("Имя", text: $order.client).textContentType(.name)
                TextField("Телефон", text: $order.phone).keyboardType(.phonePad)
                TextField("Ориентир", text: $order.landmark, axis: .vertical)
                if order.delivery == .waiting {
                    NavigationLink {
                        PointPicker(title: "Точка клиента", start: order.point) { point in
                            order.point = point
                            for stop in order.stops where stop.finishedAt == nil {
                                (stop.longitude, stop.latitude) = (point.longitude, point.latitude)
                            }
                            Task {
                                await dispatcher.refreshLegs()
                                dispatcher.announce()
                            }
                        }
                    } label: {
                        PointLabel(isSet: order.point != nil)
                    }
                }
                if let url = order.phoneURL {
                    Button("Позвонить", systemImage: "phone.fill") { openURL(url) }
                }
            }
            Section("Деньги") {
                if order.delivery == .waiting {
                    MoneyField(title: "Сумма", money: Binding(get: { order.amount }, set: { order.amount = $0 ?? .zero }))
                } else {
                    LabeledContent("Сумма", value: order.amount.text + " сомони")
                }
            }
            Section { actions }
            Section {
                Button("Удалить заказ и данные клиента", systemImage: "trash", role: .destructive) { isDeleting = true }
                    .listItemTint(Theme.danger)
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        // The sum and the point are changed right in the form.
        .onDisappear { if !isDeleted { dispatcher.publishTracking() } }
        .fullScreenCover(item: $watched) { code in ClientEyes(order: order, code: code) }
        .navigationTitle(order.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Удалить заказ? Сумма останется в итоге дня.", isPresented: $isDeleting, titleVisibility: .visible) {
            Button("Удалить", role: .destructive) {
                isDeleted = true
                dismiss()
                Task { await dispatcher.delete(order) }
            }
        }
        .confirmationDialog("Как вернули деньги?", isPresented: $isRefunding, titleVisibility: .visible) {
            Button("Наличными") { dispatcher.refund(order, by: .cash) }
            Button("Переводом") { dispatcher.refund(order, by: .transfer) }
        }
        .confirmationDialog("Как заплатил клиент?", isPresented: $isDelivering, titleVisibility: .visible) {
            Button("Наличными") { Task { await dispatcher.deliverNow(order, paidBy: .cash) } }
            Button("Переводом") { Task { await dispatcher.deliverNow(order, paidBy: .transfer) } }
        }
    }

    private func tracking(_ code: TrackingCode, _ publisher: TrackingPublisher) -> some View {
        Section {
            ShareLink(item: Messages.tracking(order: order, code: code)) {
                Label("Поделиться отслеживанием", systemImage: "square.and.arrow.up")
            }
            LabeledContent("Код") { Text(code.grouped).monospaced().textSelection(.enabled) }
            if dispatcher.isDemo {
                Button("Посмотреть глазами клиента", systemImage: "eye") { watched = code }
            }
        } header: {
            Text("Отслеживание")
        } footer: {
            if publisher.isRejected(order.id) {
                Text("Сервер не принял этот заказ. Клиент его не увидит.").foregroundStyle(Theme.danger)
            } else if publisher.isDelivered(order.id) {
                Text("Клиент видит статус, время, сумму и свою точку. Имени и телефона там нет.")
            } else {
                Text("Ждёт сеть. Ссылка заработает, когда заказ отправится.")
            }
        }
    }

    @ViewBuilder private var actions: some View {
        switch order.delivery {
        case .waiting:
            if order.availability.isReady {
                Button("Отметить: доставлен", systemImage: "checkmark") { isDelivering = true }
                Button("Отметить: клиент отказался", systemImage: "xmark") { Task { await dispatcher.refuseNow(order) } }
            } else {
                Button("Товар у меня", systemImage: "shippingbox") { order.availability = .onHand }
            }
        case .delivered:
            Button("Возврат денег", systemImage: "arrow.uturn.backward") { isRefunding = true }
        case .refused:
            Button("Вернуть в работу", systemImage: "arrow.clockwise") { dispatcher.reopen(order) }
        case .returned:
            Text("Деньги возвращены").foregroundStyle(Theme.textSecondary)
        }
    }
}

struct NewOrderScreen: View {
    let shipment: Shipment?

    @Environment(Dispatcher.self) private var dispatcher
    @Environment(\.dismiss) private var dismiss
    @State private var message = ""
    @State private var found = ParsedMessage(phones: [], amounts: [])
    @State private var client = ""
    @State private var phone = ""
    @State private var landmark = ""
    @State private var amount: Money?
    @State private var point: Coordinate?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Вставь сообщение клиента", text: $message, axis: .vertical).lineLimit(3...8)
                    PasteButton(payloadType: String.self) { texts in
                        Task { @MainActor in message = texts.first ?? message }
                    }
                    .buttonBorderShape(.capsule)
                } header: {
                    Text("Сообщение из директа")
                } footer: {
                    Text("Телефон и сумма найдутся сами, текст сообщения не сохраняется.")
                }
                Section("Клиент") {
                    TextField("Имя", text: $client).textContentType(.name)
                    TextField("Телефон", text: $phone).keyboardType(.phonePad)
                    if found.phones.count > 1 { choices(found.phones, title: { $0 }) { phone = $0 } }
                    TextField("Ориентир, например «за рынком»", text: $landmark, axis: .vertical)
                    NavigationLink {
                        PointPicker(title: "Точка клиента", start: point) { point = $0 }
                    } label: {
                        PointLabel(isSet: point != nil)
                    }
                }
                Section {
                    MoneyField(title: "Сумма", money: $amount)
                    if found.amounts.count > 1 { choices(found.amounts, title: { $0.text + " сомони" }) { amount = $0 } }
                } header: {
                    Text("Сколько получить")
                } footer: {
                    Text("Сумма нужна, чтобы сохранить заказ. Точку можно поставить позже, но без неё он не попадёт в маршрут.")
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("Новый заказ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Сохранить", action: save).disabled(amount == nil) }
            }
            .onChange(of: message) { read() }
        }
    }

    private func choices<Value: Hashable>(_ values: [Value], title: @escaping (Value) -> String, pick: @escaping (Value) -> Void) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                ForEach(values, id: \.self) { value in
                    Button(title(value)) { pick(value) }.buttonStyle(.bordered).frame(minHeight: Metrics.minTapTarget)
                }
            }
        }
    }

    private func read() {
        let result = MessageParser.parse(message)
        if let first = result.phones.first, phone.isEmpty || found.phones.contains(phone) { phone = first }
        if let first = result.amounts.first, amount == nil || found.amounts.contains(where: { $0 == amount }) { amount = first }
        found = result
    }

    private func save() {
        let order = ShopOrder(
            client: client.trimmingCharacters(in: .whitespaces), phone: phone.trimmingCharacters(in: .whitespaces),
            landmark: landmark.trimmingCharacters(in: .whitespacesAndNewlines), point: point, amount: amount ?? .zero
        )
        dismiss()
        Task { await dispatcher.add(order, to: shipment) }
    }
}
