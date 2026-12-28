//
//  TrackingPublisher.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 28/12/26.
//

import Foundation
import Network
import Observation
import RasonCore
import UIKit

/// Sends the seller's changes to the server. Without a network they wait in a file and go later.
/// Nothing in the seller's work depends on the answer.
@MainActor
@Observable
final class TrackingPublisher {
    /// Empty when there are no keys: then nothing is collected and nothing is sent.
    let server: (any TrackingServer)?
    var isOn: Bool { server != nil }

    private(set) var problem: TrackingError?
    private(set) var isLocationDenied = false
    private var outbox: TrackingOutbox { didSet { if outbox != oldValue { store() } } }

    var waitingCount: Int { outbox.waitingCount }

    @ObservationIgnored private let file: URL?
    @ObservationIgnored private let pause: @Sendable (TimeInterval) async throws -> Void
    @ObservationIgnored private var sending: Task<Void, Never>?
    @ObservationIgnored private var failures = 0
    @ObservationIgnored private var gate = PositionGate()
    @ObservationIgnored private var network: NWPathMonitor?
    @ObservationIgnored private lazy var locator = CourierLocator(
        onMove: { [weak self] in self?.report($0) },
        onDenied: { [weak self] in self?.isLocationDenied = $0 }
    )

    init(
        server: (any TrackingServer)?, file: URL? = nil, watchesNetwork: Bool = false,
        pause: @escaping @Sendable (TimeInterval) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }
    ) {
        self.server = server
        self.file = file
        self.pause = pause
        outbox = file.flatMap { try? JSONDecoder().decode(TrackingOutbox.self, from: Data(contentsOf: $0)) } ?? TrackingOutbox()
        guard server != nil, watchesNetwork else { return }
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            guard path.status == .satisfied else { return }
            Task { @MainActor in self?.retryNow() }
        }
        monitor.start(queue: .global(qos: .utility))
        network = monitor
    }

    static var defaultFile: URL { URL.applicationSupportDirectory.appending(path: "tracking-outbox.json") }

    // MARK: Changes

    func publish(_ updates: [TrackingUpdate]) {
        guard isOn else { return }
        var box = outbox
        for update in updates { box.put(update) }
        outbox = box
        send()
    }

    func remove(_ id: UUID) {
        outbox.remove(id)
        send()
    }

    func forget(_ id: UUID) { outbox.forget(id) }

    func wipe() {
        outbox.wipe()
        followCourier(false)
        send()
    }

    func isDelivered(_ id: UUID) -> Bool { outbox.isDelivered(id) }
    func isRejected(_ id: UUID) -> Bool { outbox.isRejected(id) }

    // MARK: Sending

    /// The network is back or the app is open again: no reason to wait for the next try.
    func retryNow() {
        if failures > 0 {
            sending?.cancel()
            sending = nil
        }
        send()
    }

    private func send() {
        guard let server, sending == nil, outbox.next != nil else { return }
        sending = Task { [weak self] in
            await self?.run(server)
        }
    }

    private func run(_ server: any TrackingServer) async {
        // Lets the last tap reach the server when the phone is locked right after it.
        let background = UIApplication.shared.beginBackgroundTask()
        var isInBackground = true
        func release() {
            if isInBackground { UIApplication.shared.endBackgroundTask(background) }
            isInBackground = false
        }
        defer { release() }

        var oneByOne = false
        while var step = outbox.next {
            if oneByOne, case .publish(let updates) = step { step = .publish(Array(updates.prefix(1))) }
            do {
                try await perform(step, on: server)
                if Task.isCancelled { return }
                outbox.confirm(step)
                failures = 0
                problem = nil
            } catch TrackingError.rejected {
                if Task.isCancelled { return }
                switch step {
                case .publish(let updates) where updates.count > 1: oneByOne = true
                case .publish(let updates): for update in updates { outbox.reject(update) }
                case .remove, .wipe: outbox.confirm(step)
                }
            } catch {
                if Task.isCancelled { return }
                failures += 1
                problem = error as? TrackingError ?? .unavailable
                release()
                do { try await pause(TrackingOutbox.delay(afterFailures: failures)) } catch { return }
            }
        }
        sending = nil
    }

    private func perform(_ step: TrackingOutbox.Step, on server: any TrackingServer) async throws {
        switch step {
        case .wipe: try await server.removeEverything()
        case .remove(let ids): try await server.remove(ids)
        case .publish(let updates): try await server.publish(updates)
        }
    }

    private func store() {
        guard let file, let data = try? JSONEncoder().encode(outbox) else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    // MARK: Position

    func followCourier(_ isFollowing: Bool) {
        guard isOn else { return }
        if isFollowing { locator.start() } else { locator.stop() }
    }

    /// An old position is useless, so it is dropped without a network, not kept.
    func report(_ point: Coordinate) {
        guard let server, outbox.sharesPosition, gate.opens(at: .now) else { return }
        Task { try? await server.report(point) }
    }
}
