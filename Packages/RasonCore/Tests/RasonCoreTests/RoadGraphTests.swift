//
//  RoadGraphTests.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import Foundation
import RasonCore
import Testing

@Suite struct RoadGraphTests {
    /// 0 → 1 → 2 is a one-way street, 2 → 3 → 0 the way back. Node 4 is a yard next to 0.
    private func smallTown() throws -> RoadGraph {
        let points: [(Int32, Int32)] = [(0, 0), (1_000, 0), (2_000, 0), (1_000, 1_000), (10, 10)]
        let edges: [(UInt32, UInt32, Float)] = [(0, 1, 100), (1, 2, 100), (2, 3, 150), (3, 0, 150), (4, 0, 2)]
        let names = Data(#"["","Рудаки"]"#.utf8)
        var data = Data("RSN1".utf8)
        func add<Value>(_ values: [Value]) { values.withUnsafeBytes { data.append(contentsOf: $0) } }
        add([UInt32(points.count), UInt32(edges.count), UInt32(names.count)])
        add(points.flatMap { [68_780_000 + $0.0, 38_570_000 + $0.1] })
        add((0...points.count).map { node in UInt32(edges.filter { $0.0 < node }.count) })
        add(edges.map(\.1))
        add(edges.map(\.2))
        add([1, 1, 0, 0, 0] as [UInt16])
        add([3, 3, 3, 3, 0] as [UInt8])
        data.append(names)
        return try RoadGraph(data: data)
    }

    @Test func followsOneWayStreets() throws {
        let roads = try smallTown()
        #expect(roads.route(from: 0, to: 2)?.distance == 200)
        #expect(roads.route(from: 2, to: 0)?.distance == 300)
        #expect(roads.route(from: 1, to: 1)?.distance == 0)
        #expect(roads.route(from: 0, to: 4) == nil)
        #expect(roads.route(from: 0, to: 2)?.path.points.count == 3)
    }

    @Test func snapsToAStreetNotToAYard() throws {
        let roads = try smallTown()
        #expect(roads.nearestNode(to: Coordinate(longitude: 68.78001, latitude: 38.57001)) == 0)
        #expect(roads.street(near: Coordinate(longitude: 68.7801, latitude: 38.57)) == "Рудаки")
        #expect(roads.street(near: Coordinate(longitude: 68.90, latitude: 38.57)) == nil)
    }

    @Test func plannerPutsPickupFirst() throws {
        let planner = RoutePlanner(roads: try smallTown())
        let shop = Coordinate(longitude: 68.78, latitude: 38.57)
        let pickup = RouteTask(id: UUID(), kind: .pickup, coordinate: Coordinate(longitude: 68.781, latitude: 38.571))
        let near = RouteTask(id: UUID(), kind: .delivery, coordinate: Coordinate(longitude: 68.781, latitude: 38.57), pickupID: pickup.id)
        let plan = try planner.plan(from: shop, tasks: [near, pickup], finish: shop)
        #expect(plan.order == [pickup.id, near.id])
        #expect(plan.after <= plan.before)
        #expect(try planner.plan(from: shop, tasks: [], finish: shop).after == 0)
    }

    @Test func rejectsABrokenFile() {
        #expect(throws: (any Error).self) { try RoadGraph(data: Data("RSN1".utf8)) }
        #expect(throws: (any Error).self) { try RoadGraph(data: Data(repeating: 1, count: 400)) }
    }

    @Test func pathIsCutAtADistance() {
        let path = RoadPath([(0.0), (0.001), (0.002)].map { Coordinate(longitude: 68.78 + $0, latitude: 38.57) })
        let half = path.split(at: path.length / 4)
        #expect(half.passed.count == 2)
        #expect(half.ahead.count == 3)
        #expect(abs(RoadPath(half.passed).length + RoadPath(half.ahead).length - path.length) < 0.001)
        #expect(path.split(at: 1e9).ahead.count == 1)
        #expect(RoadPath([]).point(at: 5) == nil)
    }

    @Test func headingAndMoving() {
        let point = Coordinate(longitude: 68.78, latitude: 38.57)
        let east = point.moved(forward: 100, right: 0, heading: 90)
        #expect(abs(point.distance(to: east) - 100) < 0.1)
        #expect(abs(point.heading(to: east) - 90) < 0.1)
    }

    @Test func schedule() {
        let schedule = Schedule(kilometresPerHour: 36, minutesPerStop: 4)
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let times = schedule.arrivals(legs: [600, 1_200], from: start).map(\.timeIntervalSinceReferenceDate)
        let expected: [TimeInterval] = [60, 60 + 240 + 120]
        #expect(times == expected)
        #expect(Schedule.rounded(start.addingTimeInterval(301)).timeIntervalSinceReferenceDate == 600)
    }
}
