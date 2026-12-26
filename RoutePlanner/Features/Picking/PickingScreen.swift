import SwiftUI

struct PickingScreen: View {
    let viewModel: PickingViewModel
    @Binding var path: [Screen]

    @ScaledMetric(relativeTo: .largeTitle) private var addressSize = Typography.cellAddressSize

    var body: some View {
        Group {
            if let route = viewModel.route, let item = viewModel.currentItem, let leg = viewModel.currentLeg {
                PanelLayout {
                    picture(route)
                        .pictureFrame()
                        .overlay(alignment: .bottomLeading) {
                            if viewModel.canUndo { undoButton }
                        }
                } panel: {
                    VStack(alignment: .leading, spacing: Metrics.spacingM) {
                        cell(item)
                        Text(PickText.direction(to: item, leg: leg, warehouse: viewModel.warehouse))
                            .font(Typography.body)
                            .foregroundStyle(Theme.textPrimary)
                        Divider().overlay(Theme.separator)
                        product(item)
                        progress(route, leg)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(
                        PickText.spokenStep(viewModel.currentStep + 1, of: route.items.count, item: item)
                    )
                    .accessibilityValue(PickText.direction(to: item, leg: leg, warehouse: viewModel.warehouse))
                } actions: {
                    actions
                }
            } else {
                Color.clear.screenBackground()
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Выйти из сборки", systemImage: "xmark") { path = [] }
            }
            ToolbarItem(placement: .principal) {
                Text(title)
                    .font(Typography.headline)
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.horizontal, Metrics.spacingL)
                    .frame(minHeight: Metrics.minTapTarget)
                    .background(Theme.surface, in: .capsule)
                    .accessibilityAddTraits(.isHeader)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Список товаров", systemImage: "list.bullet") { path.append(.order) }
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: viewModel.currentStep)
        .onChange(of: viewModel.currentStep) {
            // Focus stays on the button, so the next cell has to be read out.
            guard let route = viewModel.route, let item = viewModel.currentItem else { return }
            AccessibilityNotification.Announcement(
                PickText.spokenStep(viewModel.currentStep + 1, of: route.items.count, item: item)
            ).post()
        }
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
                .contentShape(.rect)
                .clipped()
                .overlay(alignment: .top) {
                    // Keeps the clock and the toolbar readable over the racks.
                    LinearGradient(colors: [Theme.background, Theme.background.opacity(0)], startPoint: .top, endPoint: .bottom)
                        .frame(height: Metrics.topFade)
                }
                .ignoresSafeArea(edges: .top)
            case .plan:
                PlanView(route: route, currentStep: viewModel.currentStep, status: viewModel.status)
                    .frame(maxWidth: .infinity)
                    .card()
                    .padding(Metrics.spacingL)
                    .readableWidth()
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint("Открывает 2D-план")
    }

    // There is no confirmation on the big buttons, so a wrong tap must be easy to take back.
    private var undoButton: some View {
        Button(action: viewModel.undo) {
            Label("Вернуть шаг \(viewModel.currentStep)", systemImage: "arrow.uturn.backward")
                .font(Typography.captionStrong)
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, Metrics.spacingL)
                .frame(minHeight: Metrics.minTapTarget)
                .background(Theme.surface, in: .capsule)
        }
        .buttonStyle(.plain)
        .padding(Metrics.spacingL)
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
        HStack(spacing: Metrics.spacingM) {
            ProductTile(product: item.product)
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
