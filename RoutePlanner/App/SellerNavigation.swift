//
//  SellerNavigation.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 28/12/26.
//

import Observation
import RasonCore
import SwiftUI

/// Where the seller is. Lives outside of the tabs, so any screen can lead to the next step.
@MainActor
@Observable
final class SellerNavigation {
    enum Tab { case shipments, orders, map, cash }

    enum Sheet: Identifiable {
        case shop, newOrder, newShipment, receive(Shipment), order(ShopOrder)

        var id: String {
            switch self {
            case .shop: "shop"
            case .newOrder: "newOrder"
            case .newShipment: "newShipment"
            case .receive(let shipment): shipment.id.uuidString
            case .order(let order): order.id.uuidString
            }
        }
    }

    var tab: Tab
    var sheet: Sheet?
    /// The map builds the route as soon as it sees this.
    var wantsRoute = false

    init(tab: Tab) {
        self.tab = tab
    }

    func perform(_ action: NextAction, orders: [ShopOrder], shipments: [Shipment]) {
        switch action {
        case .setShop: sheet = .shop
        case .addOrder: sheet = .newOrder
        case .waitForBatch: tab = .shipments
        case .receive:
            if let shipment = shipments.first(where: \.isWaitingForCheck) { sheet = .receive(shipment) }
        case .addPoint:
            if let order = orders.first(where: \.needsPoint) { sheet = .order(order) }
        case .buildRoute:
            tab = .map
            wantsRoute = true
        case .start, .drive: tab = .map
        case .countCash: tab = .cash
        }
    }
}

extension Shipment {
    var isWaitingForCheck: Bool { hasArrived && receivedAt == nil }
}

extension ShopOrder {
    /// The goods are here, but the route cannot find the client.
    var needsPoint: Bool { delivery == .waiting && availability.isReady && point == nil }
}

extension WorkState {
    init(hasShop: Bool, day: WorkDay?, orders: [ShopOrder], shipments: [Shipment]) {
        let route: Route = if let stop = day?.nextStop {
            day?.startedAt == nil ? .draft : stop.kind == .dropOff ? .lastStop : .driving
        } else {
            .none
        }
        self.init(
            hasShop: hasShop, route: route,
            toReceive: shipments.filter(\.isWaitingForCheck).count,
            ready: orders.filter(\.isReady).count,
            withoutPoint: orders.filter(\.needsPoint).count,
            inTransit: shipments.filter { !$0.hasArrived }.count,
            hasOpenCash: day.map { $0.startedAt != nil || !$0.records.isEmpty } ?? false
        )
    }
}
