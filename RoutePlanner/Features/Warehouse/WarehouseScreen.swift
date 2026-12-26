import SwiftUI

enum Screen: Hashable {
    case order, picking, plan, result, settings
}

struct WarehouseScreen: View {
    let viewModel: PickingViewModel

    @State private var path: [Screen] = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if let route = viewModel.route, let naiveRoute = viewModel.naiveRoute {
                    PanelLayout {
                        VStack(spacing: Metrics.spacingM) {
                            viewPicker
                            picture(of: route, naiveRoute: naiveRoute)
                                .pictureFrame()
                            chips(route: route, naiveRoute: naiveRoute)
                        }
                        .padding(.bottom, Metrics.spacingM)
                    } panel: {
                        summary(naiveRoute: naiveRoute)
                    } actions: {
                        mainButton
                    }
                } else {
                    ProgressView("Считаем маршрут")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .screenBackground()
                }
            }
            .navigationTitle("Склад А")
            .toolbar { toolbar }
            .navigationDestination(for: Screen.self, destination: destination)
        }
    }

    private var showsOptimal: Bool { viewModel.usesOptimalOrder || viewModel.isPicking }

    private var viewPicker: some View {
        Picker("Вид склада", selection: Bindable(viewModel).viewMode) {
            ForEach(WarehouseViewMode.allCases, id: \.self) { Text($0.title) }
        }
        .pickerStyle(.segmented)
        .controlSize(.large)
        .padding(.horizontal, Metrics.spacingL)
        .readableWidth()
    }

    private func chips(route: Route, naiveRoute: Route) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Metrics.spacingS) { chipItems(route, naiveRoute) }
            VStack(spacing: Metrics.spacingS) { chipItems(route, naiveRoute) }
        }
        .padding(.horizontal, Metrics.spacingL)
    }

    @ViewBuilder
    private func chipItems(_ route: Route, _ naiveRoute: Route) -> some View {
        if showsOptimal {
            ValueChip(
                title: viewModel.isPicking ? "Маршрут сборки" : "Новый маршрут",
                value: Format.meters(viewModel.meters(route)),
                valueColor: Theme.route
            )
            ValueChip(title: "Было", value: Format.meters(viewModel.meters(naiveRoute)))
        } else {
            ValueChip(title: "По порядку заказа", value: Format.meters(viewModel.meters(route)))
        }
    }

    @ViewBuilder
    private func picture(of route: Route, naiveRoute: Route) -> some View {
        let previousRoute = showsOptimal ? naiveRoute : nil
        let currentStep = viewModel.isPicking ? viewModel.currentStep : nil
        switch viewModel.viewMode {
        case .scene:
            InteractiveScene(
                route: route,
                previousRoute: previousRoute,
                isOptimal: showsOptimal,
                isAnimated: viewModel.settings.animatesRoute,
                currentStep: currentStep,
                status: viewModel.status
            )
        case .plan:
            PlanView(
                route: route,
                previousRoute: previousRoute,
                isOptimal: showsOptimal,
                isAnimated: viewModel.settings.animatesRoute,
                currentStep: currentStep,
                status: viewModel.status
            )
            .frame(maxWidth: .infinity)
            .card()
            .padding(.horizontal, Metrics.spacingL)
            .readableWidth()
        }
    }

    @ViewBuilder
    private func summary(naiveRoute: Route) -> some View {
        if viewModel.usesOptimalOrder, let plan = viewModel.plan, let optimalRoute = viewModel.optimalRoute {
            OptimizedSummary(viewModel: viewModel, plan: plan, optimalRoute: optimalRoute)
        } else {
            OrderSummary(viewModel: viewModel, route: naiveRoute)
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if viewModel.usesOptimalOrder && !viewModel.isPicking {
            ToolbarItem(placement: .topBarLeading) {
                Button("Маршрут по заказу", systemImage: "chevron.backward") { setOptimal(false) }
            }
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button("Список товаров", systemImage: "list.bullet") { path.append(.order) }
                .disabled(viewModel.plan == nil)
            Button("Настройки", systemImage: "gearshape") { path.append(.settings) }
        }
    }

    @ViewBuilder
    private var mainButton: some View {
        if viewModel.isPicking {
            Button(PickText.mainAction(viewModel)) { path.append(.picking) }
                .buttonStyle(FilledButtonStyle())
        } else if viewModel.usesOptimalOrder {
            Button("Начать сборку") {
                viewModel.startPicking()
                path.append(.picking)
            }
            .buttonStyle(FilledButtonStyle())
        } else {
            Button("Оптимизировать маршрут") { setOptimal(true) }
                .buttonStyle(FilledButtonStyle())
        }
    }

    private func setOptimal(_ isOptimal: Bool) {
        withAnimation(reduceMotion ? nil : Motion.screen) { viewModel.useOptimalOrder(isOptimal) }
    }

    @ViewBuilder
    private func destination(_ screen: Screen) -> some View {
        switch screen {
        case .order: OrderScreen(viewModel: viewModel, path: $path)
        case .picking: PickingScreen(viewModel: viewModel, path: $path)
        case .plan: PlanScreen(viewModel: viewModel)
        case .result: ResultScreen(viewModel: viewModel)
        case .settings: SettingsScreen(viewModel: viewModel, settings: viewModel.settings, path: $path)
        }
    }
}
