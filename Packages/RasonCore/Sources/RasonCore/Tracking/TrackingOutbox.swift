//
//  TrackingOutbox.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 28/12/26.
//

import Foundation

/// What still has to reach the server. Keeps the latest state of an order, not every step on the way to it.
public struct TrackingOutbox: Codable, Equatable, Sendable {
    public enum Step: Equatable, Sendable {
        case wipe
        case remove([UUID])
        case publish([TrackingUpdate])
    }

    public static let batchSize = 50

    private var known: [UUID: TrackingUpdate] = [:]
    private var waiting: Set<UUID> = []
    private var removals: Set<UUID> = []
    private var rejected: Set<UUID> = []
    private var wipes = false
    /// Without a single sent order there is nothing to erase and no reason to sign in.
    private var hasSent = false

    public init() {}

    public var waitingCount: Int { waiting.count + removals.count + (wipes ? 1 : 0) }
    public func isRejected(_ id: UUID) -> Bool { rejected.contains(id) }
    public func isDelivered(_ id: UUID) -> Bool { known[id] != nil && !waiting.contains(id) && !rejected.contains(id) }

    /// At least one order that is on the way and already on the server.
    public var sharesPosition: Bool {
        known.values.contains { $0.status.sharesPosition && !waiting.contains($0.id) && !rejected.contains($0.id) }
    }

    public mutating func put(_ update: TrackingUpdate) {
        guard known[update.id] != update else { return }
        known[update.id] = update
        waiting.insert(update.id)
        rejected.remove(update.id)
    }

    public mutating func remove(_ id: UUID) {
        guard known.removeValue(forKey: id) != nil else { return }
        waiting.remove(id)
        rejected.remove(id)
        removals.insert(id)
    }

    /// Closed long ago: the server has already deleted it by itself.
    public mutating func forget(_ id: UUID) {
        guard !waiting.contains(id) else { return }
        known[id] = nil
        rejected.remove(id)
    }

    public mutating func wipe() {
        let hadSent = hasSent || !known.isEmpty || wipes
        self = TrackingOutbox()
        wipes = hadSent
        hasSent = hadSent
    }

    public var next: Step? {
        if wipes { return .wipe }
        if !removals.isEmpty { return .remove(removals.sorted { $0.uuidString < $1.uuidString }) }
        let updates = waiting.compactMap { known[$0] }.sorted { $0.id.uuidString < $1.id.uuidString }
        return updates.isEmpty ? nil : .publish(Array(updates.prefix(Self.batchSize)))
    }

    /// A state that changed while it was being sent stays in the queue.
    public mutating func confirm(_ step: Step) {
        switch step {
        case .wipe: wipes = false
        case .remove(let ids): removals.subtract(ids)
        case .publish(let updates):
            hasSent = true
            for update in updates where known[update.id] == update { waiting.remove(update.id) }
        }
    }

    /// One bad order must not hold back the others.
    public mutating func reject(_ update: TrackingUpdate) {
        guard known[update.id] == update else { return }
        waiting.remove(update.id)
        rejected.insert(update.id)
    }

    /// Seconds before the next try.
    public static func delay(afterFailures count: Int) -> TimeInterval {
        min(300, pow(2, Double(min(max(count, 1), 10))))
    }
}

/// Lets a position through at most once in `interval` seconds.
public struct PositionGate: Sendable {
    public static let interval: TimeInterval = 17
    private var last: Date?

    public init() {}

    public mutating func opens(at now: Date) -> Bool {
        if let last, now.timeIntervalSince(last) < Self.interval, now >= last { return false }
        last = now
        return true
    }

    /// After a failure the next position does not have to wait.
    public mutating func reset() { last = nil }
}
