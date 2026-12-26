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

        #expect(!viewModel.isPicking)
        #expect(viewModel.collectedCount == 7)
        #expect(viewModel.skippedItems == [viewModel.order.items[0]])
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
