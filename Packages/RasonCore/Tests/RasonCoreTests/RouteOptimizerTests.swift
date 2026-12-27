//
//  RouteOptimizerTests.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import RasonCore
import Testing

@Suite struct RouteOptimizerTests {
    @Test func emptyAndSingleStop() {
        let optimizer = RouteOptimizer(distances: [[0, 1, 2], [1, 0, 1], [2, 1, 0]])
        #expect(optimizer.optimize([]) == [])
        #expect(optimizer.optimize([1]) == [1])
        #expect(optimizer.length([1]) == 2)
    }

    @Test func twoStopsInOnePlace() {
        let place: [Double] = [0, 5, 5, 0]
        let distances = place.map { from in place.map { abs($0 - from) } }
        let optimizer = RouteOptimizer(distances: distances)
        #expect(optimizer.length(optimizer.optimize([1, 2])) == 10)
    }

    @Test func neverBreaksTheOrderAndStaysCloseToTheBest() {
        var random = SeededRandom(seed: 7)
        var optimal = 0, worst = 1.0
        for _ in 0..<60 {
            let points = (0..<9).map { _ in (Double.random(in: 0...100, using: &random), Double.random(in: 0...100, using: &random)) }
            // Slightly different there and back, like one-way streets.
            let distances = points.map { from in
                points.map { to in
                    let x = from.0 - to.0, y = from.1 - to.1
                    return (x * x + y * y).squareRoot() * (from.0 < to.0 ? 1.15 : 1)
                }
            }
            let pickups = [3: 1, 4: 1, 5: 2, 6: 2]
            let optimizer = RouteOptimizer(distances: distances, pickups: pickups)
            let given = Array(1...7), result = optimizer.optimize(given)
            #expect(optimizer.isValid(result))
            #expect(result.sorted() == given)
            #expect(optimizer.length(result) <= optimizer.length(given) + 1e-9)

            let best = permutations(given).filter(optimizer.isValid).map(optimizer.length).min()!
            #expect(optimizer.length(result) >= best - 1e-9)
            let ratio = optimizer.length(result) / best
            worst = max(worst, ratio)
            if ratio < 1.000001 { optimal += 1 }
        }
        #expect(optimal >= 45)
        #expect(worst < 1.15)
    }

    private func permutations(_ values: [Int]) -> [[Int]] {
        guard values.count > 1 else { return [values] }
        return values.indices.flatMap { index in
            var rest = values
            let value = rest.remove(at: index)
            return permutations(rest).map { [value] + $0 }
        }
    }
}

struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}
