import Testing
@testable import RoutePlanner

struct SerpentineRouteTests {
    private let warehouse = Warehouse()

    @Test func sampleOrderInBothDirections() {
        let serpentine = SerpentineRoute(order: .sample)
        #expect(serpentine.route(startingFromLeft: false).meters(in: warehouse) == 114)
        #expect(serpentine.route(startingFromLeft: true).meters(in: warehouse) == 138)
        #expect(serpentine.route().meters(in: warehouse) == 114)
    }

    @Test func optimizedRouteIsShorterOnTheSampleOrder() {
        let plan = RouteOptimizer(order: .sample, warehouse: warehouse).plan()
        #expect(plan.twoOpt.savingsPercent(comparedTo: plan.serpentine) == 24)
    }

    @Test(arguments: 1...20)
    func walkIsPossibleAndPicksEverything(seed: UInt64) {
        let order = Order.random(seed: seed)
        let route = SerpentineRoute(order: order).route()
        #expect(Set(route.items) == Set(order.items))
        #expect(route.legs.count == order.items.count + 1)
        #expect(route.legs.first?.path.first == Warehouse.depot)
        #expect(route.legs.last?.path.last == Warehouse.depot)

        for (item, leg) in zip(route.items, route.legs) {
            #expect(leg.path.last == item.product.address.pickPoint)
        }
        for leg in route.legs {
            #expect(leg.path.allSatisfy(warehouse.isWalkable))
            #expect(zip(leg.path, leg.path.dropFirst()).allSatisfy { $0.neighbors.contains($1) })
        }
        let best = RouteOptimizer(order: order, warehouse: warehouse).plan().bruteForce
        #expect(best.map { $0.route.steps <= route.steps } == true)
    }
}
