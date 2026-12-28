//
//  TrackingModel.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 28/12/26.
//

import Foundation
import Observation
import RasonCore

/// Follows one order for the client: listens to the server, asks again every 30 seconds in any case.
@MainActor
@Observable
final class TrackingModel {
    enum Phase: Equatable {
        case loading
        case ready(TrackingSnapshot)
        case failed(TrackingError)
    }

    /// The last way of the van between two reported positions.
    struct Glide: Equatable {
        let id = UUID()
        let path: RoadPath
        let seconds: Double
    }

    static let pollInterval: TimeInterval = 30
    /// An older position says nothing about where the van is now.
    static let freshness: TimeInterval = 180

    let code: TrackingCode
    private(set) var phase = Phase.loading
    /// The screen shows old data because the last question got no answer.
    private(set) var isOffline = false
    private(set) var checkedAt: Date?
    private(set) var glide: Glide?
    /// The road from the van to the door, only for the client who is next.
    private(set) var road: RoadPath?

    @ObservationIgnored private let server: any TrackingServer
    @ObservationIgnored private let findRoad: (Coordinate, Coordinate) async -> RoadPath?
    @ObservationIgnored private var isAsking = false
    @ObservationIgnored private var mustAskAgain = false
    @ObservationIgnored private var lastRoad = Date.distantPast

    init(
        code: TrackingCode, server: any TrackingServer,
        findRoad: ((Coordinate, Coordinate) async -> RoadPath?)? = nil
    ) {
        self.code = code
        self.server = server
        self.findRoad = findRoad ?? { await RoadStore.shared.legs([$0, $1]).first }
    }

    /// Works while the screen is open. Cancelling the task stops both parts.
    func follow() async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.listen() }
            group.addTask { await self.poll() }
        }
    }

    private func listen() async {
        var failures = 0
        while !Task.isCancelled {
            let begin = Date.now
            for await _ in await server.changes(code) { await refresh() }
            // The connection is lost. A long one means that the server is fine and can be asked soon.
            failures = Date.now.timeIntervalSince(begin) > 60 ? 1 : failures + 1
            try? await Task.sleep(for: .seconds(min(Self.pollInterval, TrackingOutbox.delay(afterFailures: failures))))
        }
    }

    private func poll() async {
        while !Task.isCancelled {
            await refresh()
            try? await Task.sleep(for: .seconds(Self.pollInterval))
        }
    }

    /// Several signals during one question lead to one more question, not to several.
    func refresh() async {
        mustAskAgain = true
        guard !isAsking else { return }
        isAsking = true
        defer { isAsking = false }
        while mustAskAgain, !Task.isCancelled {
            mustAskAgain = false
            await ask()
        }
    }

    private func ask() async {
        do {
            let snapshot = try await server.tracking(code)
            await move(to: snapshot)
            phase = .ready(snapshot)
            isOffline = false
            checkedAt = .now
        } catch {
            guard !Task.isCancelled else { return }
            let error = error as? TrackingError ?? .unavailable
            if case .ready = phase, error != .unknownCode, error != .expired {
                isOffline = true
            } else {
                phase = .failed(error)
                glide = nil
            }
        }
    }

    // MARK: Van

    private func move(to snapshot: TrackingSnapshot) async {
        guard let courier = snapshot.courier, Date.now.timeIntervalSince(courier.updatedAt) < Self.freshness else {
            glide = nil
            road = nil
            return
        }
        var old: TrackingSnapshot.Courier?
        if case .ready(let shown) = phase { old = shown.courier }
        if glide == nil || old == nil {
            glide = Glide(path: RoadPath([courier.point]), seconds: 0)
        } else if let old, old != courier {
            let seconds = min(15, max(0.3, courier.updatedAt.timeIntervalSince(old.updatedAt)))
            glide = Glide(path: await way(from: old.point, to: courier.point), seconds: seconds)
        }
        await updateRoad(from: courier.point, snapshot)
    }

    /// Along the streets, unless the way round is so long that the van was surely somewhere else.
    private func way(from: Coordinate, to: Coordinate) async -> RoadPath {
        let straight = RoadPath([from, to])
        guard straight.length > 60, let road = await findRoad(from, to), road.length < straight.length * 2 else { return straight }
        return road
    }

    private func updateRoad(from van: Coordinate, _ snapshot: TrackingSnapshot) async {
        guard snapshot.progress.status == .next, snapshot.progress.arrival != nil, let door = snapshot.destination else {
            road = nil
            return
        }
        guard Date.now.timeIntervalSince(lastRoad) > 1 else { return }
        lastRoad = .now
        road = await findRoad(van, door)
    }
}
