//
//  DemoCourier.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 28/12/26.
//

import Foundation
import RasonCore

/// Moves the van of the demo by the clock and tells the demo server where it is.
/// The map draws the same drive, but it can be off the screen while someone looks through the client's eyes.
@MainActor
final class DemoCourier {
    private weak var dispatcher: Dispatcher?
    private let server: DemoTrackingServer
    private var legID: UUID?
    private var driving: Task<Void, Never>?
    private var playing: Task<Void, Never>?

    init(server: DemoTrackingServer) {
        self.server = server
    }

    /// Called after every change of the route.
    func update(_ dispatcher: Dispatcher) {
        self.dispatcher = dispatcher
        guard let day = dispatcher.today, day.isDriving, !day.isAtStop, let path = dispatcher.legs.first else {
            driving?.cancel()
            legID = nil
            if let point = dispatcher.courierOnRoad { Task { await server.report(point) } }
            return
        }
        guard legID != dispatcher.legID else { return }
        legID = dispatcher.legID
        driving?.cancel()
        let wait = dispatcher.toss?.isLoading == true ? 2.2 : 1.1
        driving = Task { [weak self] in await self?.drive(path, leg: dispatcher.legID, wait: wait) }
    }

    private func drive(_ path: RoadPath, leg: UUID, wait: Double) async {
        let clock = DriveClock(length: path.length, begin: Date.now.timeIntervalSinceReferenceDate + wait)
        while !Task.isCancelled {
            let now = Date.now.timeIntervalSinceReferenceDate
            if let point = path.point(at: clock.distance(at: now)) { await server.report(point) }
            if clock.part(at: now) >= 1 { break }
            try? await Task.sleep(for: .milliseconds(500))
        }
        // Normally the map has said it already.
        try? await Task.sleep(for: .milliseconds(400))
        guard !Task.isCancelled, let dispatcher, dispatcher.legID == leg, dispatcher.today?.isAtStop == false else { return }
        dispatcher.arrive()
    }

    // MARK: Client's eyes

    /// The day goes on by itself until this order is delivered, so the client screen has something to show.
    func play(until order: ShopOrder) {
        playing?.cancel()
        playing = Task { [weak self] in
            while !Task.isCancelled, order.delivery == .waiting {
                try? await Task.sleep(for: .milliseconds(200))
                if Task.isCancelled { return }
                guard let dispatcher = self?.dispatcher, let day = dispatcher.today, day.isAtStop, let stop = day.nextStop else { continue }
                if stop.kind == .dropOff { return }
                try? await Task.sleep(for: .seconds(stop.order === order ? 3 : 1.4))
                guard !Task.isCancelled, day.isAtStop, day.nextStop === stop else { continue }
                if stop.kind == .pickup {
                    await dispatcher.pickUp(marks: [:], paid: stop.shipment?.isFeePaid == true ? .zero : stop.shipment?.fee ?? .zero, method: .cash)
                } else {
                    await dispatcher.deliver(paidBy: .cash)
                }
            }
        }
    }

    /// The example is closed: nothing may touch its data after this.
    func stop() {
        pause()
        driving?.cancel()
        dispatcher = nil
    }

    func pause() {
        playing?.cancel()
        playing = nil
    }
}
