//
//  Messages.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import Foundation
import RasonCore

/// Texts that leave the app through the share sheet.
enum Messages {
    static func client(order: ShopOrder, arrival: Date, shopName: String) -> String {
        let time = Schedule.rounded(arrival).formatted(date: .omitted, time: .shortened)
        let shop = shopName.isEmpty ? "" : " из «\(shopName)»"
        return "Здравствуйте! Курьер\(shop) будет около \(time). К оплате \(order.amount.text) сомони."
    }

    /// The code goes next to the link: some messengers do not make links with an own scheme clickable.
    static func tracking(order: ShopOrder, code: TrackingCode) -> String {
        let sum = order.delivery == .waiting && order.amount > .zero ? " Сумма к оплате \(order.amount.text) сомони." : ""
        return "Отслеживайте заказ: \(TrackingLink.url(code).absoluteString)\n\(sum.isEmpty ? "" : sum.dropFirst() + "\n")"
            + "Если ссылка не открывается, введите в приложении \(AppInfo.displayName) код \(code.grouped)."
    }

    /// Route for a courier who has no app: text with map links.
    static func route(_ stops: [RouteStop], sum: (RouteStop) -> Money) -> String {
        stops.enumerated().map { index, stop in
            var lines = ["\(index + 1). \(stop.title)"]
            switch stop.kind {
            case .pickup:
                lines.append("Забрать коробок: \(stop.shipment?.waitingAtDepot.count ?? 0), заплатить \(sum(stop).magnitude.text) сомони")
            case .delivery:
                if let order = stop.order {
                    lines.append([order.client, order.phone].filter { !$0.isEmpty }.joined(separator: ", "))
                    lines.append("Получить \(order.amount.text) сомони")
                }
            case .dropOff:
                lines.append("Сдать деньги")
            }
            lines.append(mapLink(stop.coordinate))
            return lines.filter { !$0.isEmpty }.joined(separator: "\n")
        }.joined(separator: "\n\n")
    }

    static func mapLink(_ point: Coordinate) -> String {
        "https://www.google.com/maps/search/?api=1&query=\(point.latitude),\(point.longitude)"
    }
}

enum Navigator: CaseIterable, Identifiable {
    case dgis, yandex, apple

    var id: Self { self }

    var title: String {
        switch self {
        case .dgis: "2ГИС"
        case .yandex: "Яндекс Навигатор"
        case .apple: "Карты Apple"
        }
    }

    func url(to point: Coordinate) -> URL? {
        switch self {
        case .dgis: URL(string: "dgis://2gis.ru/routeSearch/rsType/car/to/\(point.longitude),\(point.latitude)")
        case .yandex: URL(string: "yandexnavi://build_route_on_map?lat_to=\(point.latitude)&lon_to=\(point.longitude)")
        case .apple: URL(string: "https://maps.apple.com/?daddr=\(point.latitude),\(point.longitude)&dirflg=d")
        }
    }
}
