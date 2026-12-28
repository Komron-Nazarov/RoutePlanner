//
//  MapStyle.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import Foundation
@preconcurrency import MapLibre

/// Builds the offline map style: vector tiles, glyphs and layers are all inside the app.
enum MapStyle {
    enum Source: String, CaseIterable {
        case route, routeRoom = "route-room", highlight, depot, pins, van, boxes

        /// Moves every frame, so it is added in code: only there a source can update without a delay.
        var isLive: Bool { self == .van || self == .boxes }
    }

    static let buildings = "buildings"
    static let pins = "pins"
    static let depot = "depot"

    static func url(_ palette: MapPalette, isDark: Bool) throws -> URL {
        guard let tiles = Bundle.main.url(forResource: "dushanbe", withExtension: "mbtiles") else { throw CocoaError(.fileNoSuchFile) }
        var sources: [String: Any] = ["city": ["type": "vector", "url": "mbtiles://" + tiles.path(percentEncoded: true)]]
        for source in Source.allCases where !source.isLive {
            sources[source.rawValue] = ["type": "geojson", "data": ["type": "FeatureCollection", "features": [Any]()]]
        }
        let style: [String: Any] = [
            "version": 8,
            "glyphs": Bundle.main.bundleURL.absoluteString + "{range}.pbf",
            "light": ["anchor": "viewport", "color": palette.light, "intensity": isDark ? 0.32 : 0.38, "position": [1.4, 215, 42]],
            "sources": sources,
            "layers": layers(palette)
        ]
        let file = URL.cachesDirectory.appending(path: isDark ? "map-dark.json" : "map-light.json")
        try JSONSerialization.data(withJSONObject: style).write(to: file, options: .atomic)
        return file
    }

    private static func layers(_ palette: MapPalette) -> [[String: Any]] {
        let isPitch: [Any] = ["==", ["get", "p"], 1]
        return [
            ["id": "land", "type": "background", "paint": ["background-color": palette.land]],
            ["id": "green", "type": "fill", "source": "city", "source-layer": "green",
             "paint": ["fill-color": ["case", isPitch, palette.pitch, palette.green] as [Any]]],
            ["id": "water", "type": "fill", "source": "city", "source-layer": "water",
             "filter": ["==", "$type", "Polygon"], "paint": ["fill-color": palette.water]],
            line("canals", layer: "water", color: palette.water, width: width(1, 3, 12), filter: ["==", "$type", "LineString"]),
            line("paths", layer: "paths", color: palette.path, width: width(0.3, 1.5, 6), minZoom: 14),
            line("rail", layer: "rail", color: palette.passed, width: width(0.5, 1.5, 4)),
            line("road-edge", layer: "roads", color: palette.roadEdge, width: roadWidth(1.18), sorted: true),
            line("roads", layer: "roads", color: byClass(palette.road, palette.road, palette.mainRoad), width: roadWidth(1), sorted: true),
            line("route-edge", source: .route, color: palette.halo, width: width(6, 12, 30)),
            line("route", source: .route, color: palette.route, width: width(4, 7.5, 20)),
            [
                "id": buildings, "type": "fill-extrusion", "source": "city", "source-layer": "homes", "minzoom": 12,
                "paint": [
                    "fill-extrusion-color": ["interpolate", ["linear"], ["get", "h"], 3, palette.homeLow, 45, palette.homeHigh] as [Any],
                    "fill-extrusion-height": ["interpolate", ["linear"], ["zoom"], 12, 0, 13, ["get", "h"]] as [Any],
                    "fill-extrusion-opacity": 0.96
                ] as [String: Any]
            ],
            // The part of the route behind the houses stays visible. From far away the whole line is on top.
            line(
                "route-behind", source: .route, color: palette.route, width: width(4, 7.5, 12),
                opacity: ["interpolate", ["linear"], ["zoom"], 14.5, 1, 16, 0.38]
            ),
            [
                "id": "streets", "type": "symbol", "source": "city", "source-layer": "roads", "minzoom": 12,
                "filter": ["all", ["has", "n"], [">=", "c", 3]] as [Any],
                "layout": [
                    "symbol-placement": "line", "text-pitch-alignment": "viewport", "text-field": ["get", "n"],
                    "text-font": ["Inter"], "text-size": ["interpolate", ["linear"], ["zoom"], 14, 11, 17, 15] as [Any],
                    "symbol-sort-key": ["-", 0, ["get", "c"]] as [Any], "symbol-spacing": 320
                ] as [String: Any],
                "paint": ["text-color": palette.text, "text-halo-color": palette.halo, "text-halo-width": 1.6] as [String: Any]
            ],
            // Invisible marks along the route. They take their place first, so no street name lands on the line.
            [
                "id": Source.routeRoom.rawValue, "type": "symbol", "source": Source.routeRoom.rawValue,
                "layout": [
                    "symbol-placement": "line", "symbol-spacing": 12, "icon-image": Source.routeRoom.rawValue,
                    "icon-allow-overlap": true, "icon-padding": 0
                ] as [String: Any]
            ],
            blocks(.highlight), blocks(.depot),
            [
                "id": pins, "type": "symbol", "source": Source.pins.rawValue,
                "layout": [
                    "icon-image": ["get", "image"], "icon-allow-overlap": true, "icon-ignore-placement": true,
                    "icon-anchor": "bottom", "symbol-sort-key": ["get", "order"]
                ] as [String: Any]
            ]
        ]
    }

    @MainActor
    static func addLiveSources(to style: MLNStyle) {
        guard let pins = style.layer(withIdentifier: pins) else { return }
        for name in Source.allCases where name.isLive {
            let source = MLNShapeSource(identifier: name.rawValue, shape: nil, options: [.synchronousUpdate: true])
            style.addSource(source)
            let layer = MLNFillExtrusionStyleLayer(identifier: name.rawValue, source: source)
            layer.fillExtrusionColor = NSExpression(mglJSONObject: ["to-color", ["get", "color"]] as [Any])
            layer.fillExtrusionBase = NSExpression(forKeyPath: "base")
            layer.fillExtrusionHeight = NSExpression(forKeyPath: "height")
            layer.fillExtrusionHasVerticalGradient = NSExpression(forConstantValue: false)
            style.insertLayer(layer, below: pins)
        }
    }

    private static func blocks(_ source: Source) -> [String: Any] {
        [
            "id": source.rawValue, "type": "fill-extrusion", "source": source.rawValue,
            "paint": [
                "fill-extrusion-color": ["to-color", ["get", "color"]] as [Any],
                "fill-extrusion-base": ["get", "base"], "fill-extrusion-height": ["get", "height"],
                "fill-extrusion-vertical-gradient": false
            ] as [String: Any]
        ]
    }

    private static func line(
        _ id: String, layer: String? = nil, source: Source? = nil, color: Any, width: [Any],
        filter: [Any]? = nil, minZoom: Double? = nil, opacity: Any = 1, sorted: Bool = false
    ) -> [String: Any] {
        var layout: [String: Any] = ["line-cap": "round", "line-join": "round"]
        if sorted { layout["line-sort-key"] = ["get", "c"] }
        var result: [String: Any] = [
            "id": id, "type": "line", "source": source?.rawValue ?? "city", "layout": layout,
            "paint": ["line-color": color, "line-width": width, "line-opacity": opacity]
        ]
        result["source-layer"] = layer
        result["filter"] = filter
        result["minzoom"] = minZoom
        return result
    }

    private static func width(_ far: Any, _ middle: Any, _ near: Any) -> [Any] {
        ["interpolate", ["exponential", 1.6], ["zoom"], 12, far, 15, middle, 18, near]
    }

    private static func byClass(_ small: Any, _ street: Any, _ main: Any) -> [Any] {
        ["case", [">=", ["get", "c"], 6], main, [">=", ["get", "c"], 4], street, small]
    }

    private static func roadWidth(_ scale: Double) -> [Any] {
        width(byClass(0.4, 1.4, 2.6), byClass(3 * scale, 7 * scale, 11 * scale), byClass(17 * scale, 34 * scale, 52 * scale))
    }
}
