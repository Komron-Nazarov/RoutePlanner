import SwiftUI

struct PickingScreen: View {
    let viewModel: PickingViewModel
    @Binding var path: [Screen]

    @ScaledMetric(relativeTo: .largeTitle) private var addressSize = Typography.cellAddressSize

    var body: some View {
        ScrollView {
            if let route = viewModel.route, let item = viewModel.currentItem, let leg = viewModel.currentLeg {
                VStack(spacing: Metrics.spacingM) {
                    picture(route)
                    VStack(alignment: .leading, spacing: Metrics.spacingM) {
                        cell(item)
                        Text(PickText.direction(to: item, leg: leg, warehouse: viewModel.warehouse))
                            .font(Typography.body)
                            .foregroundStyle(Theme.textPrimary)
                        Divider().overlay(Theme.separator)
                        product(item)
                        progress(route, leg)
                    }
                    .card()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(
                        PickText.spokenStep(viewModel.currentStep + 1, of: route.items.count, item: item)
                    )
                    .accessibilityValue(PickText.direction(to: item, leg: leg, warehouse: viewModel.warehouse))
                }
                .padding(.horizontal, Metrics.spacingL)
                .readableWidth()
            }
        }
        .screenBackground()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Выйти из сборки", systemImage: "xmark") { path = [] }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Список товаров", systemImage: "list.bullet") { path.append(.order) }
            }
        }
        .bottomActions { actions }
        .sensoryFeedback(.impact(weight: .light), trigger: viewModel.currentStep)
        .onChange(of: viewModel.isPicking) { _, isPicking in
            if !isPicking { path = [.result] }
        }
    }

    private var title: String {
        guard viewModel.isPicking, let route = viewModel.route else { return "" }
        return "Шаг \(viewModel.currentStep + 1) из \(route.items.count)"
    }

    // The camera is fixed here: no zoom or turn, a tap opens the plan.
    private func picture(_ route: Route) -> some View {
        Button {
            path.append(.plan)
        } label: {
            switch viewModel.viewMode {
            case .scene:
                WarehouseScene(
                    route: route,
                    currentStep: viewModel.currentStep,
                    status: viewModel.status,
                    camera: .closeUp
                )
                .containerRelativeFrame(.vertical) { height, _ in height * Metrics.pickingPlanShare }
                .contentShape(.rect)
                .clipShape(.rect(cornerRadius: Metrics.radiusL))
            case .plan:
                PlanView(route: route, currentStep: viewModel.currentStep, status: viewModel.status)
                    .containerRelativeFrame(.vertical) { height, _ in height * Metrics.pickingPlanShare }
                    .frame(maxWidth: .infinity)
                    .card()
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint("Открывает 2D-план")
    }

    private func cell(_ item: OrderItem) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Следующая ячейка")
                .font(Typography.caption)
                .foregroundStyle(Theme.textSecondary)
            ViewThatFits(in: .horizontal) {
                HStack {
                    address(item)
                    Spacer(minLength: Metrics.spacingS)
                    location(item)
                }
                VStack(alignment: .leading) {
                    address(item)
                    location(item)
                }
            }
        }
    }

    private func address(_ item: OrderItem) -> some View {
        Text(item.product.address.description)
            .font(Typography.cellAddress(addressSize))
            .foregroundStyle(Theme.textPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }

    private func location(_ item: OrderItem) -> some View {
        Text(PickText.location(item.product))
            .font(Typography.bodyStrong)
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, Metrics.spacingM)
            .padding(.vertical, Metrics.spacingS)
            .background(Theme.routeSoft, in: .rect(cornerRadius: Metrics.radiusS))
    }

    private func product(_ item: OrderItem) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading) {
                Text(item.product.name)
                    .font(Typography.headline)
                    .foregroundStyle(Theme.textPrimary)
                Text("Артикул \(item.product.sku)")
                    .font(Typography.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: Metrics.spacingS)
            Text("\(item.quantity) шт")
                .font(Typography.metric)
                .foregroundStyle(Theme.textPrimary)
        }
    }

    private func progress(_ route: Route, _ leg: Leg) -> some View {
        let total = viewModel.meters(route)
        return VStack(spacing: Metrics.spacingS) {
            ValueRow(
                title: "Пройдено \(Format.number(viewModel.walkedMeters)) из \(Format.meters(total))",
                value: "до ячейки \(Format.meters(viewModel.warehouse.meters(leg.steps)))"
            )
            Bar(fraction: viewModel.walkedMeters / total)
        }
    }

    private var actions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Metrics.spacingM) {
                skipButton.fixedSize(horizontal: true, vertical: false)
                collectButton
            }
            VStack(spacing: Metrics.spacingM) {
                collectButton
                skipButton
            }
        }
    }

    private var skipButton: some View {
        Button("Пропустить", action: viewModel.skip)
            .buttonStyle(FilledButtonStyle(kind: .secondary, height: Metrics.pickingButtonHeight))
    }

    private var collectButton: some View {
        Button("Собрано", action: viewModel.collect)
            .buttonStyle(FilledButtonStyle(kind: .success, height: Metrics.pickingButtonHeight))
    }
}
