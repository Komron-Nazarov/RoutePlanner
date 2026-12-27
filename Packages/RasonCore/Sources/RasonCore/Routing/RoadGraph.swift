//
//  RoadGraph.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import Foundation

/// City roads from the bundled file: nodes, one-way aware edges and street names.
public final class RoadGraph: Sendable {
    public struct Route: Sendable {
        public let distance: Double
        public let path: RoadPath
    }

    public enum LoadError: Error {
        case badFile
    }

    private let nodes: [Coordinate]
    private let firstEdge: [UInt32]
    private let target: [UInt32]
    private let metres: [Float]
    private let streetIndex: [UInt16]
    private let roadClass: [UInt8]
    private let names: [String]

    public var nodeCount: Int { nodes.count }

    /// Layout: "RSN1", counts, coordinates x1e6, edge offsets, targets, metres, street index, road class, names as JSON.
    public init(data: Data) throws {
        guard data.count > 16, data.prefix(4) == Data("RSN1".utf8) else { throw LoadError.badFile }
        var offset = 4
        func read<Value: BitwiseCopyable>(_ type: Value.Type, _ count: Int) throws -> [Value] {
            let size = count * MemoryLayout<Value>.stride
            guard count >= 0, offset + size <= data.count else { throw LoadError.badFile }
            defer { offset += size }
            return [Value](unsafeUninitializedCapacity: count) { buffer, filled in
                let start = data.startIndex + offset
                _ = data.copyBytes(to: UnsafeMutableRawBufferPointer(buffer), from: start..<(start + size))
                filled = count
            }
        }
        let counts = try read(UInt32.self, 3).map(Int.init)
        let raw = try read(Int32.self, counts[0] * 2)
        nodes = (0..<counts[0]).map {
            Coordinate(longitude: Double(raw[$0 * 2]) / 1e6, latitude: Double(raw[$0 * 2 + 1]) / 1e6)
        }
        firstEdge = try read(UInt32.self, counts[0] + 1)
        target = try read(UInt32.self, counts[1])
        metres = try read(Float.self, counts[1])
        streetIndex = try read(UInt16.self, counts[0])
        roadClass = try read(UInt8.self, counts[0])
        names = try JSONDecoder().decode([String].self, from: Data(try read(UInt8.self, counts[2])))
        guard Int(firstEdge.last ?? 0) == counts[1], target.allSatisfy({ $0 < counts[0] }),
              streetIndex.allSatisfy({ $0 < names.count }) else { throw LoadError.badFile }
    }

    /// Closest road node. Yards and service lanes are skipped, they often have no way out.
    public func nearestNode(to point: Coordinate) -> Int? {
        var best: Int?, bestDistance = Double.infinity
        for index in nodes.indices where roadClass[index] > 0 {
            let distance = point.distance(to: nodes[index])
            if distance < bestDistance { (best, bestDistance) = (index, distance) }
        }
        return best
    }

    public func coordinate(of node: Int) -> Coordinate { nodes[node] }

    public func street(near point: Coordinate, within limit: Double = 250) -> String? {
        var best: Int?, bestDistance = limit
        for index in nodes.indices where streetIndex[index] > 0 {
            let distance = point.distance(to: nodes[index])
            if distance < bestDistance { (best, bestDistance) = (index, distance) }
        }
        return best.map { names[Int(streetIndex[$0])] }
    }

    public func route(from start: Int, to finish: Int) -> Route? {
        routes(from: start, to: [finish])[finish]
    }

    /// Dijkstra that stops as soon as every wanted node is reached.
    public func routes(from start: Int, to finishes: Set<Int>) -> [Int: Route] {
        let (distance, previous) = search(from: start, to: finishes)
        var result: [Int: Route] = [:]
        for finish in finishes where distance[finish].isFinite {
            var line = [nodes[finish]], node = finish
            while node != start {
                node = Int(previous[node])
                line.append(nodes[node])
            }
            result[finish] = Route(distance: Double(distance[finish]), path: RoadPath(line.reversed()))
        }
        return result
    }

    private func search(from start: Int, to finishes: Set<Int>) -> ([Float], [Int32]) {
        var distance = [Float](repeating: .infinity, count: nodes.count)
        var previous = [Int32](repeating: -1, count: nodes.count)
        var waiting = finishes
        var heap = NodeHeap()
        distance[start] = 0
        heap.push(0, UInt32(start))
        firstEdge.withUnsafeBufferPointer { firstEdge in
            target.withUnsafeBufferPointer { target in
                metres.withUnsafeBufferPointer { metres in
                    while let (cost, node) = heap.pop() {
                        let index = Int(node)
                        if cost > distance[index] { continue }
                        if waiting.remove(index) != nil, waiting.isEmpty { return }
                        for edge in Int(firstEdge[index])..<Int(firstEdge[index + 1]) {
                            let next = Int(target[edge]), total = cost + metres[edge]
                            if total < distance[next] {
                                distance[next] = total
                                previous[next] = Int32(index)
                                heap.push(total, target[edge])
                            }
                        }
                    }
                }
            }
        }
        return (distance, previous)
    }
}

private struct NodeHeap {
    private var items: [(cost: Float, node: UInt32)] = []

    mutating func push(_ cost: Float, _ node: UInt32) {
        items.append((cost, node))
        var child = items.count - 1
        while child > 0 {
            let parent = (child - 1) / 2
            if items[parent].cost <= cost { break }
            items.swapAt(child, parent)
            child = parent
        }
    }

    mutating func pop() -> (Float, UInt32)? {
        guard let top = items.first, let last = items.popLast() else { return nil }
        guard !items.isEmpty else { return top }
        items[0] = last
        var parent = 0
        while true {
            var child = parent * 2 + 1
            guard child < items.count else { break }
            if child + 1 < items.count, items[child + 1].cost < items[child].cost { child += 1 }
            if items[parent].cost <= items[child].cost { break }
            items.swapAt(parent, child)
            parent = child
        }
        return top
    }
}
