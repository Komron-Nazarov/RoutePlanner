//
//  Coordinate.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import Foundation

public struct Coordinate: Hashable, Codable, Sendable {
    public var longitude: Double
    public var latitude: Double

    public init(longitude: Double, latitude: Double) {
        self.longitude = longitude
        self.latitude = latitude
    }

    public init?(longitude: Double?, latitude: Double?) {
        guard let longitude, let latitude else { return nil }
        self.init(longitude: longitude, latitude: latitude)
    }

    /// Metres on a flat map, accurate enough inside one city.
    public func distance(to other: Coordinate) -> Double {
        let scale = cos((latitude + other.latitude) / 2 * .pi / 180)
        let x = (other.longitude - longitude) * 111_320 * scale
        let y = (other.latitude - latitude) * 110_990
        return (x * x + y * y).squareRoot()
    }

    /// Degrees clockwise from north.
    public func heading(to other: Coordinate) -> Double {
        let x = (other.longitude - longitude) * cos(latitude * .pi / 180)
        let y = other.latitude - latitude
        let angle = atan2(x, y) * 180 / .pi
        return angle < 0 ? angle + 360 : angle
    }

    public func moved(forward: Double, right: Double, heading: Double) -> Coordinate {
        let angle = heading * .pi / 180
        let east = sin(angle) * forward + cos(angle) * right
        let north = cos(angle) * forward - sin(angle) * right
        return Coordinate(
            longitude: longitude + east / (111_320 * cos(latitude * .pi / 180)),
            latitude: latitude + north / 110_990
        )
    }
}

/// A line that can be cut at any distance, used to move the van along the road.
public struct RoadPath: Equatable, Sendable {
    public let points: [Coordinate]
    public let length: Double

    public init(_ points: [Coordinate]) {
        self.points = points
        length = zip(points, points.dropFirst()).reduce(0) { $0 + $1.0.distance(to: $1.1) }
    }

    public func split(at distance: Double) -> (passed: [Coordinate], ahead: [Coordinate]) {
        guard let first = points.first, let last = points.last else { return ([], []) }
        guard distance > 0 else { return ([first], points) }
        var left = distance
        for index in 1..<max(points.count, 1) {
            let from = points[index - 1], to = points[index]
            let step = from.distance(to: to)
            if step >= left, step > 0 {
                let part = left / step
                let middle = Coordinate(
                    longitude: from.longitude + (to.longitude - from.longitude) * part,
                    latitude: from.latitude + (to.latitude - from.latitude) * part
                )
                return (Array(points[..<index]) + [middle], [middle] + points[index...])
            }
            left -= step
        }
        return (points, [last])
    }

    public func point(at distance: Double) -> Coordinate? {
        split(at: distance).passed.last
    }
}
