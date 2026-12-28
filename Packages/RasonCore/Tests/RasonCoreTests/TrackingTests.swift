//
//  TrackingTests.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 28/12/26.
//

import Foundation
import RasonCore
import Testing

private let shop = (name: "Rason", phone: "+992 00 000 00 00")

private func update(
    _ id: UUID = UUID(), _ status: TrackingStatus = .onTheWay, stopsBefore: Int? = nil, arrival: Date? = nil, payment: PaymentMethod? = nil
) -> TrackingUpdate {
    TrackingUpdate(
        id: id, code: TrackingCode("AB23CD45EF67")!, progress: TrackingProgress(status, stopsBefore: stopsBefore, arrival: arrival),
        amount: Money(somoni: 240), payment: payment, shopName: shop.name, shopPhone: shop.phone,
        point: Coordinate(longitude: 68.78, latitude: 38.57), keepDays: 7
    )
}

@Suite struct TrackingQueueTests {
    private let first = UUID(), second = UUID(), third = UUID()
    private let noon = Date(timeIntervalSinceReferenceDate: 43_200)

    private func order(_ id: UUID, _ availability: Availability = .onHand, _ delivery: DeliveryState = .waiting, carried: Bool = false) -> TrackingQueue.Order {
        .init(id: id, availability: availability, delivery: delivery, isCarriedOver: carried)
    }

    private func queue(_ orders: [UUID?], isDriving: Bool = true, postponed: UUID? = nil, times: Bool = true) -> TrackingQueue {
        let stops = orders.map { TrackingQueue.Stop(id: UUID(), orderID: $0, isPostponed: $0 != nil && $0 == postponed) }
        let arrivals = Dictionary(uniqueKeysWithValues: stops.enumerated().map { ($1.id, noon.addingTimeInterval(Double($0) * 600 + 61)) })
        return TrackingQueue(ahead: stops, isDriving: isDriving, arrivals: times ? arrivals : [:])
    }

    @Test func countsTheStopsBeforeEveryClient() {
        let queue = queue([first, second, third, nil])
        #expect(queue.progress(of: order(first)) == TrackingProgress(.next, stopsBefore: 0, arrival: noon.addingTimeInterval(300)))
        #expect(queue.progress(of: order(second)) == TrackingProgress(.onTheWay, stopsBefore: 1, arrival: noon.addingTimeInterval(900)))
        #expect(queue.progress(of: order(third)).stopsBefore == 2)
    }

    @Test func parcelAtTheDepotIsOnlyAccepted() {
        let queue = queue([first, nil, second, nil])
        #expect(queue.progress(of: order(second, .atDepot)).status == .accepted)
        #expect(queue.progress(of: order(second, .atDepot)).stopsBefore == 2)
        #expect(queue.progress(of: order(second)).status == .onTheWay)
    }

    @Test func draftShowsNoQueueAndNoTime() {
        let queue = queue([first, second, nil], isDriving: false)
        #expect(queue.progress(of: order(first)) == TrackingProgress(.pickedUp))
        #expect(queue.progress(of: order(second, .atDepot)) == TrackingProgress(.accepted))
    }

    @Test func courierAtTheDoorHasNoTime() {
        #expect(queue([first, nil], times: false).progress(of: order(first)) == TrackingProgress(.next, stopsBefore: 0))
    }

    @Test func postponedClientIsNextWhenTheTurnComes() {
        #expect(queue([first, second, nil], postponed: second).progress(of: order(second)).status == .postponed)
        #expect(queue([first, second, nil], postponed: second).progress(of: order(second)).stopsBefore == 1)
        #expect(queue([second, nil], postponed: second).progress(of: order(second)).status == .next)
    }

    @Test(arguments: [
        (DeliveryState.delivered, TrackingStatus.delivered), (.returned, .delivered), (.refused, .refused)
    ])
    func closedOrderHasNoQueue(delivery: DeliveryState, status: TrackingStatus) {
        #expect(queue([first, nil]).progress(of: order(first, .onHand, delivery)) == TrackingProgress(status))
    }

    @Test func whatDidNotArriveIsPostponed() {
        #expect(queue([nil]).progress(of: order(first, .missing)).status == .postponed)
        #expect(queue([nil]).progress(of: order(first, .damaged)).status == .postponed)
        #expect(queue([]).progress(of: order(first, carried: true)).status == .postponed)
        #expect(queue([]).progress(of: order(first)).status == .pickedUp)
        #expect(queue([]).progress(of: order(first, .inTransit)).status == .accepted)
    }

    @Test func positionIsSharedOnlyOnTheWay() {
        #expect(TrackingStatus.allCases.filter(\.sharesPosition) == [.onTheWay, .next])
    }
}

@Suite struct TrackingCodeTests {
    @Test func codesAreLongAndDifferent() {
        let codes = Set((0..<2_000).map { _ in TrackingCode.random() })
        #expect(codes.count == 2_000)
        #expect(codes.allSatisfy { $0.text.count == 12 && TrackingCode($0.text) == $0 })
        #expect(TrackingCode.alphabet.count == 31 && !TrackingCode.alphabet.contains { "01OIL".contains($0) })
    }

    @Test(arguments: [
        "AB23CD45EF67", "ab23cd45ef67", " AB23 CD45 EF67 ", "ab23-cd45-ef67", "tezroute://track/AB23CD45EF67",
        "TEZROUTE://TRACK/ab23cd45ef67", "Отслеживайте заказ: tezroute://track/AB23CD45EF67. Сумма к оплате 240 сомони",
        "Код AB23 CD45 EF67, сумма 240"
    ])
    func readsWhateverIsPasted(text: String) {
        #expect(TrackingCode(anywhereIn: text)?.text == "AB23CD45EF67")
    }

    @Test(arguments: ["", "AB23", "AB23CD45EF6O", "AB23CD45EF678", "tezroute://track/", "Здравствуйте, где мой заказ?", "+992 90 123 45 67"])
    func refusesOtherText(text: String) {
        #expect(TrackingCode(anywhereIn: text) == nil)
    }

    @Test func linkAndBack() throws {
        let code = try #require(TrackingCode("AB23CD45EF67"))
        #expect(TrackingLink.url(code).absoluteString == "tezroute://track/AB23CD45EF67")
        #expect(TrackingLink.code(from: TrackingLink.url(code)) == code)
        #expect(TrackingLink.code(from: URL(string: "tezroute://pay/AB23CD45EF67")!) == nil)
        #expect(TrackingLink.code(from: URL(string: "https://track/AB23CD45EF67")!) == nil)
        #expect(code.grouped == "AB23 CD45 EF67")
    }
}

@Suite struct TrackingKeysTests {
    private func token(role: String) -> String {
        let body = Data(#"{"iss":"supabase","role":"\#(role)"}"#.utf8).base64EncodedString().replacing("=", with: "")
        return "e30.\(body).c2ln"
    }

    @Test func takesThePublicKeys() throws {
        let new = try TrackingKeys.read(address: "abc.supabase.co", key: "sb_publishable_x").get()
        #expect(new.url.absoluteString == "https://abc.supabase.co")
        #expect(try TrackingKeys.read(address: "https://abc.supabase.co/", key: token(role: "anon")).get().url == new.url)
        #expect(try TrackingKeys.read(address: "127.0.0.1:54321", key: "sb_publishable_x").get().url.scheme == "http")
    }

    @Test func refusesTheSecretOnes() {
        #expect(TrackingKeys.read(address: "abc.supabase.co", key: "sb_secret_x") == .failure(.secretKey))
        #expect(TrackingKeys.read(address: "abc.supabase.co", key: token(role: "service_role")) == .failure(.secretKey))
    }

    @Test func saysWhatIsWrong() {
        #expect(TrackingKeys.read(address: nil, key: nil) == .failure(.missing))
        #expect(TrackingKeys.read(address: "$(SUPABASE_URL)", key: "") == .failure(.missing))
        #expect(TrackingKeys.read(address: "https:", key: "sb_publishable_x") == .failure(.wrongAddress))
        #expect(TrackingKeys.read(address: "abc.supabase.co", key: "hello") == .failure(.wrongKey))
    }
}

@Suite struct TrackingOutboxTests {
    @Test func keepsOnlyTheLatestState() {
        let id = UUID()
        var outbox = TrackingOutbox()
        outbox.put(update(id, .accepted))
        outbox.put(update(id, .onTheWay))
        outbox.put(update(id, .delivered))
        #expect(outbox.waitingCount == 1)
        #expect(outbox.next == .publish([update(id, .delivered)]))
    }

    @Test func changeDuringSendingIsNotLost() throws {
        let id = UUID()
        var outbox = TrackingOutbox()
        outbox.put(update(id, .onTheWay))
        let step = try #require(outbox.next)
        outbox.put(update(id, .next))
        outbox.confirm(step)
        #expect(outbox.next == .publish([update(id, .next)]))
        outbox.confirm(.publish([update(id, .next)]))
        #expect(outbox.next == nil)
        outbox.put(update(id, .next))
        #expect(outbox.next == nil)
    }

    @Test func deletionReplacesTheUpdate() {
        let id = UUID()
        var outbox = TrackingOutbox()
        outbox.put(update(id))
        outbox.remove(id)
        #expect(outbox.next == .remove([id]))
        outbox.confirm(.remove([id]))
        #expect(outbox.next == nil)
        outbox.remove(UUID())
        #expect(outbox.next == nil)
    }

    @Test func wipeGoesFirstAndOnlyWhenNeeded() {
        var outbox = TrackingOutbox()
        outbox.wipe()
        #expect(outbox.next == nil)
        outbox.put(update())
        outbox.confirm(outbox.next!)
        outbox.wipe()
        let fresh = update()
        outbox.put(fresh)
        #expect(outbox.next == .wipe)
        outbox.confirm(.wipe)
        #expect(outbox.next == .publish([fresh]))
    }

    @Test func badOrderDoesNotHoldTheOthers() {
        let bad = update(), good = update()
        var outbox = TrackingOutbox()
        outbox.put(bad)
        outbox.put(good)
        outbox.reject(bad)
        #expect(outbox.next == .publish([good]))
        #expect(outbox.isRejected(bad.id))
        #expect(!outbox.isDelivered(good.id))
    }

    @Test func survivesARestart() throws {
        var outbox = TrackingOutbox()
        outbox.put(update(UUID(), .next, stopsBefore: 0, arrival: Date(timeIntervalSinceReferenceDate: 600), payment: .cash))
        outbox.put(update())
        let copy = try JSONDecoder().decode(TrackingOutbox.self, from: JSONEncoder().encode(outbox))
        #expect(copy == outbox)
    }

    @Test func waitsLongerAfterEveryFailure() {
        #expect((1...10).map(TrackingOutbox.delay) == [2, 4, 8, 16, 32, 64, 128, 256, 300, 300])
    }

    @Test func positionsAreRare() {
        var gate = PositionGate()
        let now = Date.now
        let opened = [0, 5, 16, 17, 30, 34].filter { gate.opens(at: now.addingTimeInterval($0)) }
        #expect(opened == [0, 17, 34])
        #expect((15...20).contains(PositionGate.interval))
    }
}

@Suite struct TrackingFormatTests {
    @Test func emptyValuesAreWrittenAsNull() throws {
        let data = try JSONEncoder().encode(update(UUID(), .accepted))
        let row = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(row.keys) == [
            "id", "tracking_code", "status", "stops_before", "arrives_at", "amount_dirams", "payment_method",
            "shop_name", "shop_phone", "latitude", "longitude", "keep_days"
        ])
        #expect(row["stops_before"] is NSNull && row["arrives_at"] is NSNull && row["payment_method"] is NSNull)
        #expect(row["status"] as? String == "accepted")
    }

    @Test func readsTheAnswer() throws {
        let json = """
        {"state":"ok","order":{"status":"on_the_way","stops_before":2,"arrives_at":1798476000,"amount_dirams":24000,"payment_method":null,
        "shop_name":"Rason","shop_phone":"+992","latitude":38.57,"longitude":68.78,"updated_at":1798470000.25},
        "position":{"latitude":38.56,"longitude":68.77,"updated_at":1798470001}}
        """
        let snapshot = try JSONDecoder().decode(TrackingReply.self, from: Data(json.utf8)).result.get()
        #expect(snapshot.progress == TrackingProgress(.onTheWay, stopsBefore: 2, arrival: Date(timeIntervalSince1970: 1_798_476_000)))
        #expect(snapshot.amount == Money(somoni: 240))
        #expect(snapshot.courier?.point == Coordinate(longitude: 68.77, latitude: 38.56))
    }

    @Test(arguments: [("unknown", TrackingError.unknownCode), ("expired", .expired)])
    func readsTheRefusal(state: String, error: TrackingError) throws {
        let reply = try JSONDecoder().decode(TrackingReply.self, from: Data(#"{"state":"\#(state)"}"#.utf8))
        #expect(throws: error) { try reply.result.get() }
    }

    @Test func demoAnswerHidesThePositionOfAClosedOrder() {
        let courier = TrackingSnapshot.Courier(point: Coordinate(longitude: 68.7, latitude: 38.5), updatedAt: .now)
        #expect(TrackingSnapshot(update(UUID(), .next), courier: courier, updatedAt: .now).courier == courier)
        #expect(TrackingSnapshot(update(UUID(), .delivered), courier: courier, updatedAt: .now).courier == nil)
    }
}

@Suite struct DriveClockTests {
    @Test func startsAndEndsWhereItShould() {
        let clock = DriveClock(length: 1_000, begin: 10)
        #expect(clock.distance(at: 0) == 0)
        #expect(clock.distance(at: 10 + clock.seconds / 2) == 500)
        #expect(clock.distance(at: 100) == 1_000)
        #expect(DriveClock(length: 90, begin: 0, seconds: 3).distance(at: 1) == 30)
    }
}
