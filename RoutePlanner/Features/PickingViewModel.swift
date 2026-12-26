import Observation

enum StepStatus: String, Codable, Sendable {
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
    private var isFinished = false
    private var history: [(route: Route, statuses: [StepStatus])] = []

    private let calculator = RouteCalculator()

    init(settings: AppSettings, order: Order = .sample) {
        self.settings = settings
        viewMode = settings.defaultView
        self.order = order
        restorePicking()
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
        history = []
        settings.savedPicking = nil
    }

    // MARK: Picking

    var isPicking: Bool {
        startedRoute != nil && !isFinished
    }

    // Everything is done, only the way back to the depot is left.
    var isReturning: Bool {
        isPicking && currentStep == startedRoute?.items.count
    }

    var currentStep: Int { finishedSteps.count }

    var currentItem: OrderItem? {
        isPicking && !isReturning ? startedRoute?.items[currentStep] : nil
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
        return finishedSteps.indices
            .filter { finishedSteps[$0] == .skipped && !startedRoute.isRepeated(after: $0) }
            .map { startedRoute.items[$0] }
    }

    // Extra distance for coming back to cells that were empty the first time.
    var returnMeters: Double {
        guard let startedRoute else { return 0 }
        let firstVisits = startedRoute.items.indices
            .filter { !startedRoute.isReturn($0) }
            .compactMap { order.items.firstIndex(of: startedRoute.items[$0]) }
        let planned = RouteOptimizer(order: order, warehouse: warehouse).route(through: firstVisits.map { $0 + 1 })
        return warehouse.meters(startedRoute.steps - planned.steps)
    }

    // The last skipped item that was tried only once.
    var returnVisit: ReturnVisit? {
        guard isPicking, let startedRoute else { return nil }
        let missing = skippedItems.last { item in startedRoute.items.count { $0 == item } == 1 }
        return missing.flatMap {
            ReturnFinder(warehouse: warehouse).bestVisit(to: $0, in: startedRoute, from: currentStep)
        }
    }

    func status(ofStep step: Int) -> StepStatus {
        guard isPicking else { return .pending }
        if step < finishedSteps.count { return finishedSteps[step] }
        return step == currentStep ? .current : .pending
    }

    func startPicking() {
        guard !isPicking, let route else { return }
        finishedSteps = []
        history = []
        isFinished = false
        startedRoute = route
        savePicking()
    }

    func collect() { finishStep(as: .collected) }
    func skip() { finishStep(as: .skipped) }

    func plan(_ visit: ReturnVisit) {
        guard isPicking else { return }
        remember()
        startedRoute = visit.route
        savePicking()
    }

    func finish() {
        guard isReturning else { return }
        isFinished = true
        history = []
        settings.savedPicking = nil
    }

    var canUndo: Bool { isPicking && !history.isEmpty }

    func undo() {
        guard isPicking, let last = history.popLast() else { return }
        startedRoute = last.route
        finishedSteps = last.statuses
        savePicking()
    }

    private func finishStep(as status: StepStatus) {
        guard currentItem != nil else { return }
        remember()
        finishedSteps.append(status)
        savePicking()
    }

    private func remember() {
        guard let startedRoute else { return }
        history.append((startedRoute, finishedSteps))
    }

    // MARK: Saving

    private func savePicking() {
        guard let startedRoute else { return }
        settings.savedPicking = SavedPicking(
            order: order,
            usesOptimalOrder: usesOptimalOrder,
            stops: startedRoute.items.compactMap(order.items.firstIndex),
            statuses: finishedSteps
        )
    }

    private func restorePicking() {
        guard let saved = settings.savedPicking else { return }
        order = saved.order
        usesOptimalOrder = saved.usesOptimalOrder
        finishedSteps = saved.statuses
        // Index 0 of the optimizer is the depot.
        startedRoute = RouteOptimizer(order: order, warehouse: warehouse).route(through: saved.stops.map { $0 + 1 })
    }
}
