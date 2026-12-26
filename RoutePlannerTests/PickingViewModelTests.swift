import Foundation
import Testing
@testable import RoutePlanner

@MainActor
struct PickingViewModelTests {
    private let viewModel = PickingViewModel(
        settings: AppSettings(defaults: UserDefaults(suiteName: UUID().uuidString)!)
    )

    @Test func showsOrderRouteUntilOptimized() async {
        await viewModel.loadPlan()
        #expect(viewModel.route.map(viewModel.meters) == 153)
        viewModel.useOptimalOrder(true)
        #expect(viewModel.route.map(viewModel.meters) == 87)
        #expect(viewModel.savedMeters == 66)
        #expect(Format.duration(viewModel.savedSeconds) == "55 с")
    }

    @Test func routeStaysFixedWhilePicking() async {
        await viewModel.loadPlan()
        viewModel.useOptimalOrder(true)
        viewModel.startPicking()
        let started = viewModel.route
        viewModel.collect()

        viewModel.useOptimalOrder(false)
        viewModel.settings.algorithm = .nearestNeighbor
        viewModel.startPicking()

        #expect(viewModel.route == started)
        #expect(viewModel.currentStep == 1)
    }

    @Test func progressComesFromFinishedLegs() async {
        await viewModel.loadPlan()
        viewModel.useOptimalOrder(true)
        viewModel.startPicking()
        for _ in 1...3 { viewModel.collect() }

        #expect(viewModel.currentItem?.product.address == CellAddress(.f, 9))
        #expect(viewModel.walkedMeters == 18)
        #expect(viewModel.currentLeg?.steps == 6)
        #expect(viewModel.status(ofStep: 2) == .collected)
        #expect(viewModel.status(ofStep: 3) == .current)
        #expect(viewModel.status(ofStep: 4) == .pending)
    }

    @Test func undoReturnsToThePreviousStep() async {
        await viewModel.loadPlan()
        viewModel.undo()
        #expect(!viewModel.canUndo)

        viewModel.startPicking()
        let first = viewModel.currentItem
        viewModel.skip()
        #expect(viewModel.canUndo)
        viewModel.undo()

        #expect(viewModel.currentItem == first)
        #expect(viewModel.walkedMeters == 0)
        #expect(viewModel.skippedItems.isEmpty)
        #expect(!viewModel.canUndo)
    }

    @Test func countsSkippedItems() async {
        await viewModel.loadPlan()
        viewModel.startPicking()
        viewModel.skip()
        for _ in 1...7 { viewModel.collect() }

        #expect(viewModel.isReturning)
        #expect(viewModel.currentItem == nil)
        #expect(viewModel.currentLeg?.steps == viewModel.route?.legs.last?.steps)
        viewModel.finish()
        #expect(!viewModel.isPicking)
        #expect(viewModel.collectedCount == 7)
        #expect(viewModel.skippedItems == [viewModel.order.items[0]])
    }

    @Test func offersToComeBackAlongTheWay() async throws {
        await viewModel.loadPlan()
        viewModel.useOptimalOrder(true)
        viewModel.startPicking()
        for _ in 1...3 { viewModel.collect() }
        #expect(viewModel.returnVisit == nil)
        viewModel.skip()

        let visit = try #require(viewModel.returnVisit)
        #expect(visit.item.product.address == CellAddress(.f, 9))
        #expect(viewModel.warehouse.meters(visit.extraSteps) == 9)
        #expect(PickText.returnTitle(visit, currentStep: viewModel.currentStep) == "Вернуться к F-09 после H-10")

        viewModel.plan(visit)
        #expect(viewModel.returnVisit == nil)
        #expect(viewModel.skippedItems.isEmpty)
        #expect(viewModel.route.map(viewModel.meters) == 96)
        #expect(viewModel.returnMeters == 9)

        // The rest of the order is the same: H-10, back to F-09, then B-10.
        let addresses = viewModel.route?.items.dropFirst(4).prefix(3).map(\.product.address)
        #expect(addresses == [CellAddress(.h, 10), CellAddress(.f, 9), CellAddress(.b, 10)])

        for _ in 1...5 { viewModel.collect() }
        #expect(viewModel.isReturning)
        #expect(viewModel.collectedCount == 8)
    }

    @Test func comingBackAtTheVeryEndCostsMore() async throws {
        await viewModel.loadPlan()
        viewModel.useOptimalOrder(true)
        viewModel.startPicking()
        for _ in 1...3 { viewModel.collect() }
        viewModel.skip()
        for _ in 1...4 { viewModel.collect() }

        let visit = try #require(viewModel.returnVisit)
        #expect(viewModel.isReturning)
        #expect(viewModel.warehouse.meters(visit.extraSteps) == 30)
        viewModel.plan(visit)
        #expect(viewModel.currentItem == visit.item)

        // Still not there: the item stays skipped and is not offered again.
        viewModel.skip()
        #expect(viewModel.isReturning)
        #expect(viewModel.returnVisit == nil)
        #expect(viewModel.skippedItems == [visit.item])
    }

    @Test func pickingContinuesAfterRestart() async throws {
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        let first = PickingViewModel(settings: AppSettings(defaults: defaults), order: .random(seed: 3))
        await first.loadPlan()
        first.useOptimalOrder(true)
        first.startPicking()
        first.collect()
        first.skip()
        first.plan(try #require(first.returnVisit))

        let second = PickingViewModel(settings: AppSettings(defaults: defaults))
        #expect(second.order == first.order)
        #expect(second.isPicking)
        #expect(second.currentStep == 2)
        #expect(second.route?.items == first.route?.items)
        #expect(second.route?.steps == first.route?.steps)
        #expect(second.status(ofStep: 1) == .skipped)

        while !second.isReturning { second.collect() }
        second.finish()
        #expect(!PickingViewModel(settings: AppSettings(defaults: defaults)).isPicking)
    }

    @Test func brokenSaveIsIgnored() throws {
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        let settings = AppSettings(defaults: defaults)
        settings.savedPicking = SavedPicking(order: .sample, usesOptimalOrder: true, stops: [0, 99], statuses: [])
        #expect(!PickingViewModel(settings: AppSettings(defaults: defaults)).isPicking)
    }

    @Test func newOrderResetsPicking() async {
        await viewModel.loadPlan()
        viewModel.useOptimalOrder(true)
        viewModel.startPicking()
        viewModel.replaceOrder(with: .random(number: 7))

        #expect(viewModel.plan == nil)
        #expect(!viewModel.isPicking)
        #expect(!viewModel.usesOptimalOrder)
        await viewModel.loadPlan()
        #expect(viewModel.route?.items == viewModel.order.items)
    }

    @Test func settingsAreRestored() throws {
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        let settings = AppSettings(defaults: defaults)
        #expect(settings.cellSize == 1.5)
        settings.cellSize = 2
        settings.algorithm = .nearestNeighbor
        settings.animatesRoute = false

        let restored = AppSettings(defaults: defaults)
        #expect(restored.cellSize == 2)
        #expect(restored.algorithm == .nearestNeighbor)
        #expect(!restored.animatesRoute)
    }
}
