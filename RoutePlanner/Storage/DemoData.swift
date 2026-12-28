//
//  DemoData.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import Foundation
import RasonCore
import SwiftData

/// Made-up shop for the demo mode. Names, phones and landmarks are not real.
enum DemoData {
    static let shop = Coordinate(longitude: 68.7862, latitude: 38.5732)
    static let depot = Coordinate(longitude: 68.7636, latitude: 38.5616)

    static let shopName = "Пример"
    static let shopPhone = "+992 00 000 00 99"

    @MainActor
    static func fill(_ context: ModelContext, now: Date = .now) {
        let china = Shipment(origin: "Китай", weight: 38, fee: Money(somoni: 340), expectedAt: now, depotName: "Карго на Каххорова", depot: depot)
        china.hasArrived = true
        let turkey = Shipment(origin: "Турция", weight: 24, fee: Money(somoni: 260), expectedAt: now.addingTimeInterval(7 * 86_400), depotName: "Карго на Каххорова", depot: depot)
        context.insert(china)
        context.insert(turkey)

        let clients: [(String, Int, Double, Double, String)] = [
            ("Мадина", 180, 68.7900, 38.5774, "Дом с аптекой на углу"),
            ("Фаррух", 240, 68.7734, 38.5752, "За школой, синие ворота"),
            ("Ситора", 95, 68.7922, 38.5673, "Напротив мойки"),
            ("Нигина", 320, 68.7652, 38.5803, "За рынком, второй подъезд"),
            ("Далер", 150, 68.7763, 38.5814, "Над цветочным, третий этаж"),
            ("Зарина", 410, 68.7835, 38.5817, "Белый дом у остановки"),
            ("Рустам", 210, 68.7936, 38.5814, "Рядом с пекарней"),
            ("Лола", 75, 68.7673, 38.5706, "Дом у моста"),
            ("Шахло", 260, 68.7770, 38.5634, "Двор за банком"),
            ("Джамшед", 130, 68.7868, 38.5605, "Гараж у светофора"),
            ("Парвина", 190, 68.7954, 38.5738, "Салон на первом этаже"),
            ("Сомон", 165, 68.7814, 38.5778, "Магазин тканей")
        ]
        for (index, client) in clients.enumerated() {
            let order = ShopOrder(
                client: client.0,
                phone: "+992 00 000 " + (index < 9 ? "00 0\(index + 1)" : "00 \(index + 1)"),
                landmark: client.4,
                point: Coordinate(longitude: client.2, latitude: client.3),
                amount: Money(somoni: client.1)
            )
            order.createdAt = now.addingTimeInterval(Double(index) - 60)
            context.insert(order)
            if index > 2 {
                order.shipment = china
                order.availability = .inTransit
            }
        }
        for (index, name) in ["Умед", "Фируза", "Сухроб"].enumerated() {
            let order = ShopOrder(client: name, phone: "", landmark: "", point: nil, amount: Money(somoni: 120 + index * 45))
            context.insert(order)
            order.shipment = turkey
            order.availability = .inTransit
        }
        try? context.save()
    }
}
