//
//  TrackingTexts.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 28/12/26.
//

import Foundation
import RasonCore

/// Every word the client reads about the order.
extension TrackingStatus {
    var title: String {
        switch self {
        case .accepted: "Принят"
        case .pickedUp: "Забран из карго"
        case .onTheWay: "В пути"
        case .next: "Следующий у вас"
        case .delivered: "Доставлен"
        case .refused: "Отказ"
        case .postponed: "Перенесён"
        }
    }

    var symbol: String {
        switch self {
        case .accepted: "checkmark.seal.fill"
        case .pickedUp: "shippingbox.fill"
        case .onTheWay: "truck.box.fill"
        case .next: "house.fill"
        case .delivered: "checkmark"
        case .refused: "xmark"
        case .postponed: "clock.arrow.circlepath"
        }
    }

    var explanation: String {
        switch self {
        case .accepted: "Магазин готовит заказ к доставке."
        case .pickedUp: "Заказ у магазина. Скажем, когда курьер выедет."
        case .onTheWay: "Курьер уже развозит заказы."
        case .next: "Курьер едет к вам."
        case .delivered: "Заказ у вас. Спасибо!"
        case .refused: "Заказ отменён. Если это ошибка, позвоните в магазин."
        case .postponed: "Магазин привезёт заказ позже."
        }
    }
}

extension TrackingProgress {
    /// The courier stands at the door.
    var isHere: Bool { status == .next && arrival == nil }

    var headline: String { isHere ? "Курьер у вас" : status.title }

    var explanation: String { isHere ? "Можно встречать." : status.explanation }

    func arrivalText(now: Date = .now) -> String? {
        guard let arrival else { return nil }
        return arrival < now ? "с минуты на минуту" : "примерно к \(Format.time(arrival))"
    }

    var queueText: String? {
        guard let stopsBefore, stopsBefore > 0 else { return nil }
        return "До вас " + Format.plural(stopsBefore, "остановка", "остановки", "остановок")
    }
}

extension TrackingSnapshot {
    var paymentText: String {
        switch (progress.status, payment) {
        case (.delivered, .cash): "Оплачено наличными"
        case (.delivered, .transfer): "Оплачено переводом"
        case (.delivered, nil): "Оплачено"
        case (.refused, _): "Платить не нужно"
        default: "Наличными или переводом при получении"
        }
    }
}

extension TrackingError {
    var title: String {
        switch self {
        case .unknownCode: "Заказ не найден"
        case .expired: "Срок отслеживания истёк"
        case .offline: "Нет сети"
        case .rejected, .unavailable, .anonymousSignInIsOff, .tablesAreMissing: "Сервер не отвечает"
        }
    }

    var clientText: String {
        switch self {
        case .unknownCode: "Проверьте код в сообщении от магазина. Если он верный, заказ уже удалён."
        case .expired: "Заказ давно закрыт, и магазин больше не хранит его данные."
        case .offline: "Проверьте интернет. Экран обновится сам, когда связь появится."
        case .rejected, .unavailable, .anonymousSignInIsOff, .tablesAreMissing: "Попробуем ещё раз через полминуты. Можно позвонить в магазин."
        }
    }

    /// For the seller, in the settings.
    var sellerText: String {
        switch self {
        case .offline: "Нет сети. Изменения отправятся сами."
        case .anonymousSignInIsOff: "В Supabase выключен анонимный вход: Authentication, Sign In / Providers, Allow anonymous sign-ins."
        case .tablesAreMissing: "В Supabase нет таблиц. Примени файлы из supabase/migrations."
        default: "Сервер не отвечает. Попробуем ещё раз."
        }
    }

    var symbol: String {
        switch self {
        case .unknownCode: "magnifyingglass"
        case .expired: "calendar.badge.clock"
        case .offline: "wifi.slash"
        default: "exclamationmark.icloud"
        }
    }
}

extension TrackingKeys.Problem {
    var text: String {
        switch self {
        case .missing:
            "Живое отслеживание выключено: нет ключей Supabase. Скопируй Config/Secrets.example.xcconfig в Config/Secrets.xcconfig, впиши SUPABASE_URL и SUPABASE_ANON_KEY и собери приложение заново. Пример работает и без ключей."
        case .wrongAddress:
            "SUPABASE_URL в Config/Secrets.xcconfig записан неверно. Нужен адрес без https://, например abcdefgh.supabase.co."
        case .secretKey:
            "В Config/Secrets.xcconfig лежит секретный ключ. Убери его, нужен publishable или anon key."
        case .wrongKey:
            "SUPABASE_ANON_KEY в Config/Secrets.xcconfig не похож на ключ Supabase. Нужен publishable или anon key."
        }
    }
}
