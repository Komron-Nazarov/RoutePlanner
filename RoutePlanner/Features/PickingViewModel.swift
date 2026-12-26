import Observation

enum StepStatus: Sendable {
    case pending, current, collected, skipped
}

@MainActor
@Observable
final class PickingViewModel {
    let settings: AppSettings
    var viewMode: WarehouseViewMode

    private(set) var order: Order
    private(set) var plan: RoutePlan?
    private(set) var usesOptimalOrder = false

    // Set when picking starts and kept until the next start, so the order of steps can't change midway.
    private var startedRoute: Route?
    private var finishedSteps: [StepStatus] = []

    private let calculator = RouteCalculator()

    init(settings: AppSettings, order: Order = .sample) {
        self.settings = settings
        viewMode = settings.defaultView
        self.order = order
    }

    var warehouse: Warehouse { Warehouse(cellSize: settings.cellSize) }

    // MARK: Routes

    var naiveRoute: Route? { plan?.naive }
    var optimalRoute: Route? { plan?.route(for: settings.algorithm) }

    var route: Route? {
        if isPicking { return startedRoute }
        return usesOptimalOrder ? optimalRoute : naiveRoute
    }

    var savingsPercent: Int {
        guard let naiveRoute, let optimalRoute else { return 0 }
        return optimalRoute.savingsPercent(comparedTo: naiveRoute)
    }

    var savedMeters: Double {
        guard let naiveRoute, let optimalRoute else { return 0 }
        return warehouse.meters(naiveRoute.steps - optimalRoute.steps)
    }

    var savedSeconds: Double { savedMeters / settings.speed }

    func meters(_ route: Route) -> Double { route.meters(in: warehouse) }
    func seconds(_ route: Route) -> Double { route.seconds(in: warehouse, speed: settings.speed) }

    func loadPlan() async {
        guard plan == nil else { return }
        let requested = order
        let result = await calculator.plan(for: requested, in: warehouse)
        // The order may have been replaced while the calculation was running.
        guard requested == order else { return }
        plan = result
    }

    func useOptimalOrder(_ isOptimal: Bool) {
        guard !isPicking else { return }
        usesOptimalOrder = isOptimal
    }

    func replaceOrder(with newOrder: Order) {
        order = newOrder
        plan = nil
        usesOptimalOrder = false
        startedRoute = nil
        finishedSteps = []
    }

    // MARK: Picking

    var isPicking: Bool {
        guard let startedRoute else { return false }
        return finishedSteps.count < startedRoute.items.count
    }

    var currentStep: Int { finishedSteps.count }

    var currentItem: OrderItem? {
        isPicking ? startedRoute?.items[currentStep] : nil
    }

    var currentLeg: Leg? {
        isPicking ? startedRoute?.legs[currentStep] : nil
    }

    var walkedMeters: Double {
        guard let startedRoute else { return 0 }
        return warehouse.meters(startedRoute.legs.prefix(currentStep).reduce(0) { $0 + $1.steps })
    }

    var collectedCount: Int { finishedSteps.count { $0 == .collected } }

    var skippedItems: [OrderItem] {
        guard let startedRoute else { return [] }
        return zip(startedRoute.items, finishedSteps).filter { $0.1 == .skipped }.map(\.0)
    }

    func status(ofStep step: Int) -> StepStatus {
        guard isPicking else { return .pending }
        if step < finishedSteps.count { return finishedSteps[step] }
        return step == currentStep ? .current : .pending
    }

    func startPicking() {
        guard !isPicking, let route else { return }
        finishedSteps = []
        startedRoute = route
    }

    func collect() { finishStep(as: .collected) }
    func skip() { finishStep(as: .skipped) }

    var canUndo: Bool { isPicking && !finishedSteps.isEmpty }

    func undo() {
        guard canUndo else { return }
        finishedSteps.removeLast()
    }

    private func finishStep(as status: StepStatus) {
        guard isPicking else { return }
        finishedSteps.append(status)
    }
}
