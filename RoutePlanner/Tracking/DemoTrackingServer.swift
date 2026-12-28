//
//  DemoTrackingServer.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 28/12/26.
//

import Foundation
import RasonCore

/// The same contract in memory: seller and client on one phone, no network and no keys.
actor DemoTrackingServer: TrackingServer {
    private var orders: [UUID: (update: TrackingUpdate, changedAt: Date)] = [:]
    private var courier: TrackingSnapshot.Courier?
    private var listeners: [UUID: (code: String, signal: AsyncStream<Void>.Continuation)] = [:]

    func publish(_ updates: [TrackingUpdate]) {
        for update in updates {
            orders[update.id] = (update, .now)
            signal(update.code)
        }
    }

    func remove(_ ids: [UUID]) {
        for id in ids {
            guard let removed = orders.removeValue(forKey: id) else { continue }
            signal(removed.update.code)
        }
    }

    func removeEverything() {
        remove(Array(orders.keys))
    }

    func report(_ position: Coordinate) {
        courier = .init(point: position, updatedAt: .now)
        for order in orders.values where order.update.status.sharesPosition { signal(order.update.code) }
    }

    func tracking(_ code: TrackingCode) throws -> TrackingSnapshot {
        guard let order = orders.values.first(where: { $0.update.code == code.text }) else { throw TrackingError.unknownCode }
        return TrackingSnapshot(order.update, courier: courier, updatedAt: order.changedAt)
    }

    func changes(_ code: TrackingCode) -> AsyncStream<Void> {
        let id = UUID()
        let (stream, signal) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        listeners[id] = (code.text, signal)
        signal.onTermination = { _ in Task { await self.leave(id) } }
        return stream
    }

    private func leave(_ id: UUID) { listeners[id] = nil }

    private func signal(_ code: String) {
        for listener in listeners.values where listener.code == code { listener.signal.yield() }
    }
}
