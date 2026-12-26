import Testing
@testable import RoutePlanner

struct RouteHintsTests {
    @Test func countsTripsToTheBack() {
        let plan = RouteOptimizer(order: .sample, warehouse: Warehouse()).plan()
        #expect(plan.naive.tripsToTheBack == 3)
        #expect(plan.twoOpt.tripsToTheBack == 1)
    }

    @Test func sideDependsOnWalkingDirection() {
        let deeper = Leg(path: [GridPoint(x: 9, y: 6), GridPoint(x: 9, y: 7)])
        let back = Leg(path: [GridPoint(x: 9, y: 8), GridPoint(x: 9, y: 7)])
        #expect(deeper.side(of: CellAddress(.f, 7)) == .left)
        #expect(deeper.side(of: CellAddress(.g, 7)) == .right)
        #expect(back.side(of: CellAddress(.f, 7)) == .right)
        #expect(Leg(path: [GridPoint(x: 9, y: 7)]).side(of: CellAddress(.f, 7)) == nil)
    }

    // Seeds where 2-opt stops above the best route must exist, or the check on the result screen is pointless.
    @Test func provenBestNeedsBruteForce() {
        let plans = (UInt64(1)...30).map {
            RouteOptimizer(order: .random(seed: $0), warehouse: Warehouse()).plan()
        }
        #expect(plans.contains { !$0.isProvenBest($0.twoOpt) })
        for plan in plans {
            #expect(plan.isProvenBest(plan.twoOpt) == (plan.twoOpt.steps == plan.bruteForce?.route.steps))
        }
    }

    @Test(arguments: [(1, "1 штука"), (3, "3 штуки"), (5, "5 штук"), (11, "11 штук"), (22, "22 штуки")])
    func plurals(value: Int, text: String) {
        #expect(Format.count(value, "штука", "штуки", "штук") == text)
    }

    @Test func formats() {
        #expect(Format.meters(19.5) == "19,5 м")
        #expect(Format.clock(127.5) == "2:08")
        #expect(Format.duration(127.5) == "2 мин 8 с")
        #expect(Format.distance(6600) == "6,6 км")
        #expect(Format.savings(43) == "−43%")
    }
}
