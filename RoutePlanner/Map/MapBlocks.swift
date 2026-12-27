//
//  MapBlocks.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import Foundation
@preconcurrency import MapLibre
import RasonCore

/// Simple 3D models made of boxes: the van, the cargo depot and the parcels.
enum MapBlocks {
    private static let boxesInVanLimit = 18
    private static let boxesInYardLimit = 20

    /// Places boxes in metres: forward and right from the origin.
    private struct Frame {
        let origin: Coordinate
        let heading: Double
        let scale: Double

        func box(
            _ forward: Double, _ right: Double, _ length: Double, _ width: Double,
            from base: Double, to top: Double, _ color: String
        ) -> MLNPolygonFeature {
            let corners = [(forward, right), (forward + length, right), (forward + length, right + width), (forward, right + width), (forward, right)]
            var points = corners.map { origin.moved(forward: $0.0 * scale, right: $0.1 * scale, heading: heading).location }
            let feature = MLNPolygonFeature(coordinates: &points, count: UInt(points.count))
            feature.attributes = ["color": color, "base": base * scale, "height": top * scale]
            return feature
        }

        func parcel(_ forward: Double, _ right: Double, _ base: Double, size: Double, isDamaged: Bool = false) -> [MLNPolygonFeature] {
            [
                box(forward, right, size, size, from: base, to: base + size * 0.86, isDamaged ? MapPalette.damagedCarton : MapPalette.carton),
                box(forward, right + size * 0.4, size, size * 0.2, from: base + size * 0.86, to: base + size * 0.9, isDamaged ? MapPalette.damagedTape : MapPalette.tape)
            ]
        }
    }

    /// Models grow when the map is zoomed out, otherwise they turn into dots.
    private static func growth(_ zoom: Double, limit: Double) -> Double {
        min(limit, max(1, pow(2, 16.4 - zoom)))
    }

    static func van(at point: Coordinate, heading: Double, boxes: Int, zoom: Double) -> [MLNPolygonFeature] {
        let frame = Frame(origin: point, heading: heading, scale: 2.1 * growth(zoom, limit: 9))
        let body = MapPalette.van, bed = MapPalette.vanBed, dark = MapPalette.vanDark, lamp = MapPalette.vanLamp
        var shapes = [
            frame.box(-5.4, -2.7, 10.9, 5.4, from: 0.5, to: 1.3, dark),
            frame.box(-4.4, -2.9, 1.8, 5.8, from: 0, to: 1.6, dark),
            frame.box(2.8, -2.9, 1.8, 5.8, from: 0, to: 1.6, dark),
            frame.box(-5.4, -2.7, 7.6, 5.4, from: 1.3, to: 1.7, bed),
            frame.box(-5.4, -2.7, 7.6, 0.3, from: 1.7, to: 2.9, body),
            frame.box(-5.4, 2.4, 7.6, 0.3, from: 1.7, to: 2.9, body),
            frame.box(-5.4, -2.4, 0.3, 4.8, from: 1.7, to: 2.9, body),
            frame.box(1.9, -2.4, 0.3, 4.8, from: 1.7, to: 4.6, body),
            frame.box(2.4, -2.5, 3.1, 5, from: 1.3, to: 2.9, body),
            frame.box(2.4, -2.4, 2.2, 4.8, from: 2.9, to: 4.3, dark),
            frame.box(2.4, -2.4, 2, 4.8, from: 4.3, to: 4.7, body),
            frame.box(5.4, -2.1, 0.15, 0.9, from: 1.7, to: 2.3, lamp),
            frame.box(5.4, 1.2, 0.15, 0.9, from: 1.7, to: 2.3, lamp)
        ]
        for index in 0..<min(max(boxes, 0), boxesInVanLimit) {
            let row = Double(index / 2 % 3), layer = Double(index / 6)
            shapes += frame.parcel(-0.4 - 2.25 * row, index % 2 == 0 ? -2.2 : 0.15, 1.7 + layer * 1.9, size: 2.1)
        }
        return shapes
    }

    static func depot(_ depot: CityScene.Depot, palette: MapPalette, zoom: Double) -> [MLNPolygonFeature] {
        let frame = Frame(origin: depot.point, heading: depot.heading, scale: 1.45 * growth(zoom, limit: 4))
        let wall = palette.depotWall, stripe = MapPalette.pickup, gate = MapPalette.vanDark
        var shapes: [MLNPolygonFeature] = []
        if depot.hasBuilding {
            shapes = [
                frame.box(-14, -13, 14, 26, from: 0, to: 7, wall),
                frame.box(-14.2, -13.2, 14.4, 26.4, from: 7, to: 8.2, stripe),
                frame.box(-13, -12, 12, 24, from: 8.2, to: 9, wall),
                frame.box(-10.5, -12, 7, 24, from: 9, to: 9.8, wall),
                frame.box(0, -9.5, 0.3, 8, from: 0, to: 5.5, gate),
                frame.box(0, 1.5, 0.3, 8, from: 0, to: 5.5, gate),
                frame.box(0, -10.5, 2.6, 21, from: 5.8, to: 6.2, stripe),
                frame.box(0, -13, 12, 26, from: 0, to: 0.15, palette.depotYard)
            ]
        }
        for index in 0..<min(depot.boxes, boxesInYardLimit) {
            let row = Double(index / 5 % 2), layer = Double(index / 10)
            shapes += frame.parcel(
                4 + 3.6 * row, -9.2 + 3.9 * Double(index % 5), 0.15 + layer * 2.8,
                size: 3.1, isDamaged: index < depot.damaged
            )
        }
        return shapes
    }

    /// Moves the walls of a closed outline outwards, so a painted house does not flicker against the original.
    static func grown(_ outline: [Coordinate], by metres: Double) -> [Coordinate] {
        let corners = Array(outline.dropLast())
        guard corners.count > 2 else { return outline }
        let area = zip(corners, corners.dropFirst() + corners.prefix(1)).reduce(0) {
            $0 + $1.0.longitude * $1.1.latitude - $1.1.longitude * $1.0.latitude
        }
        let side = area > 0 ? 1.0 : -1.0
        let moved = corners.indices.map { index in
            let corner = corners[index]
            let before = corners[(index + corners.count - 1) % corners.count].heading(to: corner)
            let after = corner.heading(to: corners[(index + 1) % corners.count])
            return corner
                .moved(forward: 0, right: metres * side, heading: before)
                .moved(forward: 0, right: metres * side, heading: after)
        }
        return moved + moved.prefix(1)
    }

    static func contains(_ outline: [Coordinate], _ point: Coordinate) -> Bool {
        var isInside = false
        for (a, b) in zip(outline, outline.dropFirst()) where (a.latitude > point.latitude) != (b.latitude > point.latitude) {
            let part = (point.latitude - a.latitude) / (b.latitude - a.latitude)
            if point.longitude < a.longitude + (b.longitude - a.longitude) * part { isInside.toggle() }
        }
        return isInside
    }

    static func flying(from start: Coordinate, to finish: Coordinate, part: Double) -> [MLNPolygonFeature] {
        let point = Coordinate(
            longitude: start.longitude + (finish.longitude - start.longitude) * part,
            latitude: start.latitude + (finish.latitude - start.latitude) * part
        )
        return Frame(origin: point, heading: part * 280, scale: 2.1).parcel(-1, -1, 3 + sin(part * .pi) * 9, size: 2.1)
    }
}

extension Coordinate {
    var location: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }

    init(_ location: CLLocationCoordinate2D) {
        self.init(longitude: location.longitude, latitude: location.latitude)
    }
}
