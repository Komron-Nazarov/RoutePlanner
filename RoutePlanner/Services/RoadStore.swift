//
//  RoadStore.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import Foundation
import RasonCore

/// Loads the bundled road graph once and keeps the heavy searches off the main thread.
actor RoadStore {
    static let shared = RoadStore()

    private var loading: Task<RoadGraph, Error>?

    private func graph() async throws -> RoadGraph {
        if let loading { return try await loading.value }
        let task = Task.detached(priority: .userInitiated) {
            guard let url = Bundle.main.url(forResource: "roads", withExtension: "bin") else { throw CocoaError(.fileNoSuchFile) }
            return try RoadGraph(data: Data(contentsOf: url, options: .mappedIfSafe))
        }
        loading = task
        return try await task.value
    }

    func warmUp() async {
        _ = try? await graph()
    }

    func plan(from start: Coordinate, tasks: [RouteTask], finish: Coordinate) async throws -> RoutePlan {
        try RoutePlanner(roads: await graph()).plan(from: start, tasks: tasks, finish: finish)
    }

    func legs(_ points: [Coordinate]) async -> [RoadPath] {
        guard let graph = try? await graph() else { return [] }
        let planner = RoutePlanner(roads: graph)
        return zip(points, points.dropFirst()).map { start, finish in
            planner.leg(from: start, to: finish)?.path ?? RoadPath([start, finish])
        }
    }

    func road(near point: Coordinate) async -> Coordinate? {
        guard let graph = try? await graph() else { return nil }
        return graph.nearestNode(to: point).map(graph.coordinate(of:))
    }

    func street(near point: Coordinate) async -> String? {
        try? await graph().street(near: point)
    }
}
