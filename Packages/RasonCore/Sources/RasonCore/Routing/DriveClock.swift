//
//  DriveClock.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 28/12/26.
//

import Foundation

/// Where the van of the demo is at a moment. The map and the client screen use the same clock.
public struct DriveClock: Equatable, Sendable {
    public let length: Double
    public let begin: TimeInterval
    public let seconds: Double
    public let isSmooth: Bool

    /// The van of the demo: starts and stops softly.
    public init(length: Double, begin: TimeInterval) {
        self.init(length: length, begin: begin, seconds: min(9, max(3.5, length / 170)), isSmooth: true)
    }

    /// Same speed all the way, to join two reported positions.
    public init(length: Double, begin: TimeInterval, seconds: Double, isSmooth: Bool = false) {
        self.length = length
        self.begin = begin
        self.seconds = seconds
        self.isSmooth = isSmooth
    }

    public func part(at now: TimeInterval) -> Double {
        seconds > 0 ? min(1, max(0, (now - begin) / seconds)) : 1
    }

    public func distance(at now: TimeInterval) -> Double {
        let part = part(at: now)
        return length * (isSmooth ? part * part * (3 - 2 * part) : part)
    }
}
