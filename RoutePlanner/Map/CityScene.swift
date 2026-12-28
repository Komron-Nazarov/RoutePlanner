//
//  CityScene.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import Foundation
import RasonCore

/// What the map shows. Views build it from the data, the map only draws.
struct CityScene: Equatable {
    struct Pin: Equatable, Identifiable {
        enum State { case open, next, done, failed }

        let id: UUID
        let kind: StopKind
        let point: Coordinate
        var number: Int?
        var state = State.open
    }

    struct Depot: Equatable {
        let point: Coordinate
        /// The gate looks at the road.
        let heading: Double
        let boxes: Int
        let damaged: Int
        let hasBuilding: Bool
    }

    struct Van: Equatable {
        let legID: UUID
        /// From where the courier is now to the next stop.
        let path: RoadPath
        let boxes: Int
        let drives: Bool
        /// Seconds between two reported positions. Then the van goes on from where it is, without a pause.
        var glide: Double?
    }

    var pins: [Pin] = []
    var route: [RoadPath] = []
    var depots: [Depot] = []
    var van: Van?
    var target: Pin?
    var isFlat = false
    var showsLocation = false
}

enum CameraMove: Equatable {
    case overview([Coordinate])
    case follow
    case stop(Coordinate)
    case look(Coordinate)
    case pick(Coordinate)
}

struct CameraCommand: Equatable {
    let id = UUID()
    let move: CameraMove
}
