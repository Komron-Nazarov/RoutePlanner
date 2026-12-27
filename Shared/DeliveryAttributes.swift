//
//  DeliveryAttributes.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import ActivityKit
import Foundation

struct DeliveryAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        enum Kind: String, Codable { case pickup, delivery, dropOff }

        var kind: Kind
        var number: Int
        var total: Int
        var title: String
        var sum: String
        var arrival: Date
        var hasArrived: Bool
    }

    var appName: String
}
