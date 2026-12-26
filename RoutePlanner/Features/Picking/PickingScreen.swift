import SwiftUI

struct PickingScreen: View {
    let viewModel: PickingViewModel
    @Binding var path: [Screen]

    @ScaledMetric(relativeTo: .largeTitle) private var addressSize = Typography.cellAddressSize

    var body: some View {
        Group {
            if viewModel.isPicking, let route = viewModel.route, let leg = viewModel.currentLeg {
                PanelLayout {
                    picture(route)
                        .pictureFrame()
                        .overlay(alignment: .bottomLeading) {
                            if viewModel.canUndo { undoButton }
                        }
                } panel: {
                    VStack(spacing: Metrics.spacingM) {
                        if let item = viewModel.currentItem {
                            step(item, route: route, leg: leg)
                        } else {
                            wayBack(route: route, leg: leg)
                        }
                        if let visit = viewModel.returnVisit { returnButton(visit) }
                    }
                } actions: {
                    if viewModel.isReturning { finishButton } else { actions }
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
            guard viewModel.isPicking, let route = viewModel.route, let leg = viewModel.currentLeg else { return }
            let text = viewModel.currentItem.map {
                PickText.spokenStep(viewModel.currentStep + 1, of: route.items.count, item: $0)
            }
            AccessibilityNotification.Announcement(text ?? spokenWayBack(leg)).post()
        }
        .onChange(of: viewModel.isPicking) { _, isPicking in
            if !isPicking { path = [.result] }
        }
    }

    private var title: String {
        guard viewModel.isPicking, let route = viewModel.route else { return "" }
        if viewModel.isReturning { return "Последний шаг" }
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
                .ignoresSafeArea(edges: .top)
                .overlay { topFade }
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

    // Keeps the clock and the toolbar readable over the racks.
    private var topFade: some View {
        GeometryReader { proxy in
            let height = proxy.safeAreaInsets.top
            LinearGradient(
                colors: [Theme.background, Theme.background.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: height)
            .offset(y: -height)
        }
        .allowsHitTesting(false)
    }

    // There is no confirmation on the big buttons, so a wrong tap must be easy to take back.
    private var undoButton: some View {
        Button(action: viewModel.undo) {
            Label("Отменить", systemImage: "arrow.uturn.backward")
                .font(Typography.captionStrong)
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, Metrics.spacingL)
                .frame(minHeight: Metrics.minTapTarget)
                .background(Theme.surface, in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Возвращает предыдущий шаг")
        .padding(Metrics.spacingL)
    }

    private func step(_ item: OrderItem, route: Route, leg: Leg) -> some View {
        let direction = PickText.direction(to: item, leg: leg, warehouse: viewModel.warehouse)
        return VStack(alignment: .leading, spacing: Metrics.spacingM) {
            cell(item, isReturn: route.isReturn(viewModel.currentStep))
            Text(direction)
                .font(Typography.body)
                .foregroundStyle(Theme.textPrimary)
            Divider().overlay(Theme.separator)
            product(item)
            progress(route, leg)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(PickText.spokenStep(viewModel.currentStep + 1, of: route.items.count, item: item))
        .accessibilityValue(direction)
    }

    private func wayBack(route: Route, leg: Leg) -> some View {
        VStack(alignment: .leading, spacing: Metrics.spacingM) {
            Text("Вернитесь на упаковку")
                .font(Typography.title)
                .foregroundStyle(Theme.textPrimary)
            Text(collectedText)
                .font(Typography.body)
                .foregroundStyle(Theme.textPrimary)
            Divider().overlay(Theme.separator)
            progress(route, leg, target: "до упаковки")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenWayBack(leg))
        .accessibilityValue(collectedText)
    }

    private var collectedText: String {
        "Собрано \(viewModel.collectedCount) из \(viewModel.order.items.count)"
    }

    private func spokenWayBack(_ leg: Leg) -> String {
        "Вернитесь на упаковку, \(Format.meters(viewModel.warehouse.meters(leg.steps)))"
    }

    private func returnButton(_ visit: ReturnVisit) -> some View {
        Button { viewModel.plan(visit) } label: {
            HStack(spacing: Metrics.spacingM) {
                Image(systemName: "arrow.uturn.left.circle.fill").foregroundStyle(Theme.route)
                Text(PickText.returnTitle(visit, currentStep: viewModel.currentStep))
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Text("+\(Format.meters(viewModel.warehouse.meters(visit.extraSteps)))").monospacedDigit()
            }
            .font(Typography.captionStrong)
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, Metrics.spacingM)
            .padding(.vertical, Metrics.spacingS)
            .frame(minHeight: Metrics.minTapTarget)
            .background(Theme.routeSoft, in: .rect(cornerRadius: Metrics.radiusS))
        }
        .buttonStyle(.plain)
    }

    private var finishButton: some View {
        Button("Заказ на упаковке", action: viewModel.finish)
            .buttonStyle(FilledButtonStyle(kind: .success, height: Metrics.pickingButtonHeight))
    }

    private func cell(_ item: OrderItem, isReturn: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(isReturn ? "Ещё раз к пропущенной ячейке" : "Следующая ячейка")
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
                article(item.product.sku)
            }
            Spacer(minLength: Metrics.spacingS)
            Text("\(item.quantity) шт")
                .font(Typography.metric)
                .foregroundStyle(Theme.textPrimary)
        }
    }

    private func article(_ sku: String) -> some View {
        let parts = PickText.article(sku)
        let ending = Text(parts.ending).bold().foregroundStyle(Theme.textPrimary)
        return Text("\(parts.start)\(ending)")
            .font(Typography.article)
            .foregroundStyle(Theme.textSecondary)
    }

    private func progress(_ route: Route, _ leg: Leg, target: String = "до ячейки") -> some View {
        let total = viewModel.meters(route)
        return VStack(spacing: Metrics.spacingS) {
            ValueRow(
                title: "Пройдено \(Format.number(viewModel.walkedMeters)) из \(Format.meters(total))",
                value: "\(target) \(Format.meters(viewModel.warehouse.meters(leg.steps)))"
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
