import Testing
@testable import RoutePlanner

struct RouteOptimizerTests {
    private let warehouse = Warehouse()

    @Test func sampleOrderMatchesReference() throws {
        let plan = RouteOptimizer(order: .sample, warehouse: warehouse).plan()
        let bruteForce = try #require(plan.bruteForce)

        #expect(plan.naive.meters(in: warehouse) == 153)
        #expect(plan.nearestNeighbor.meters(in: warehouse) == 102)
        #expect(plan.twoOpt.meters(in: warehouse) == 87)
        #expect(bruteForce.route.meters(in: warehouse) == 87)
        #expect(bruteForce.checkedCount == 40_320)
        #expect(plan.savingsPercent == 43)
    }

    @Test func sampleLegsMatchReference() {
        let route = RouteOptimizer(order: .sample, warehouse: warehouse).plan().twoOpt

        #expect(route.items.map(\.product.address.description)
            == ["E-02", "D-04", "G-03", "F-09", "H-10", "B-10", "C-08", "A-02"])
        #expect(route.legs.map { warehouse.meters($0.steps) }
            == [3, 3, 12, 9, 12, 19.5, 3, 13.5, 12])
    }

    @Test func timeDependsOnSpeed() {
        let naive = RouteOptimizer(order: .sample, warehouse: warehouse).plan().naive
        #expect(abs(naive.seconds(in: warehouse) - 127.5) < 0.001)
        #expect(abs(naive.seconds(in: warehouse, speed: 1.5) - 102) < 0.001)
    }

    @Test(arguments: UInt64(1)...20)
    func randomOrders(seed: UInt64) throws {
        let order = Order.random(seed: seed)
        let plan = RouteOptimizer(order: order, warehouse: warehouse).plan()
        let bruteForce = try #require(plan.bruteForce)

        #expect(plan.twoOpt.steps <= plan.nearestNeighbor.steps)
        #expect(plan.twoOpt.steps >= bruteForce.route.steps)

        for route in [plan.naive, plan.nearestNeighbor, plan.twoOpt, bruteForce.route] {
            expectComplete(route, for: order)
        }
    }

    @Test func nearestNeighborKeepsOrderOnTies() {
        // B-03 and C-03 face each other across one aisle, so the distance is the same.
        let items = [CellAddress(.c, 3), CellAddress(.b, 3)].map {
            OrderItem(product: Product(name: "\($0)", address: $0, shelf: 1), quantity: 1)
        }
        let plan = RouteOptimizer(order: Order(number: 1, items: items), warehouse: warehouse).plan()
        #expect(plan.nearestNeighbor.items == items)
    }

    @Test(arguments: [0, 1, 2])
    func tinyOrders(count: Int) {
        let order = Order.random(seed: 1, count: count)
        let plan = RouteOptimizer(order: order, warehouse: warehouse).plan()
        expectComplete(plan.twoOpt, for: order)
        #expect(plan.twoOpt.steps == plan.bruteForce?.route.steps)
    }

    @Test func skipsBruteForceForBigOrders() {
        let order = Order.random(seed: 1, count: 30)
        let plan = RouteOptimizer(order: order, warehouse: warehouse).plan()
        #expect(plan.bruteForce == nil)
        #expect(plan.twoOpt.steps <= plan.nearestNeighbor.steps)
        expectComplete(plan.twoOpt, for: order)
    }

    @Test func calculatorReturnsPlan() async {
        let plan = await RouteCalculator().plan(for: .sample, in: warehouse)
        #expect(plan.savingsPercent == 43)
    }

    private func expectComplete(_ route: Route, for order: Order) {
        #expect(route.legs.count == order.items.count + 1)
        #expect(route.legs.first?.path.first == GridPoint(x: 6, y: 0))
        #expect(route.legs.last?.path.last == GridPoint(x: 6, y: 0))
        #expect(route.items.count == order.items.count)
        #expect(Set(route.items) == Set(order.items))
        for (item, leg) in zip(route.items, route.legs) {
            #expect(leg.path.last == item.product.address.pickPoint)
        }
        for (leg, next) in zip(route.legs, route.legs.dropFirst()) {
            #expect(leg.path.last == next.path.first)
        }
    }
}
