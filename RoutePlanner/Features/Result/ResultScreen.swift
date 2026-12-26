import SwiftUI

struct ResultScreen: View {
    let viewModel: PickingViewModel
    @ScaledMetric(relativeTo: .largeTitle) private var resultSize = Typography.resultSize

    private static let ordersPerShift = 100.0

    var body: some View {
        ScrollView {
            if let plan = viewModel.plan, let route = viewModel.optimalRoute {
                VStack(alignment: .leading, spacing: Metrics.spacingL) {
                    collected
                    savings(plan, route)
                    lengths(plan)
                    if let bruteForce = plan.bruteForce {
                        check(bruteForce, plan: plan, route: route)
                    }
                    if viewModel.savedMeters > 0 { shift }
                }
                .padding(.horizontal, Metrics.spacingL)
                .padding(.bottom, Metrics.spacingL)
                .readableWidth()
            }
        }
        .screenBackground()
        .navigationTitle("Результат")
        .bottomActions {
            ShareLink(item: shareText) { Text("Поделиться результатом") }
                .buttonStyle(FilledButtonStyle(kind: .secondary))
        }
    }

    @ViewBuilder
    private var collected: some View {
        VStack(alignment: .leading, spacing: Metrics.spacingXS) {
            Text(
                "Заказ \(String(viewModel.order.number)) · собрано \(viewModel.collectedCount) "
                    + "из \(viewModel.order.items.count)"
            )
            .foregroundStyle(Theme.textSecondary)
            if viewModel.returnMeters > 0 {
                Text("С возвратом к пропущенной ячейке: +\(Format.meters(viewModel.returnMeters))")
                    .foregroundStyle(Theme.textSecondary)
            }
            if !viewModel.skippedItems.isEmpty {
                Label(
                    "Пропущено: " + viewModel.skippedItems.map(\.product.name).joined(separator: ", "),
                    systemImage: "forward.fill"
                )
                .foregroundStyle(Theme.textPrimary)
            }
        }
        .font(Typography.caption)
    }

    private func savings(_ plan: RoutePlan, _ route: Route) -> some View {
        VStack(alignment: .leading, spacing: Metrics.spacingS) {
            Text(Format.savings(viewModel.savingsPercent))
                .font(Typography.result(resultSize))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text("\(Format.meters(viewModel.meters(route))) вместо \(Format.meters(viewModel.meters(plan.naive)))")
                .font(Typography.headline)
            Text(
                "На этом заказе это \(Format.meters(viewModel.savedMeters)) "
                    + "и ≈ \(Format.duration(viewModel.savedSeconds)) "
                    + "при скорости \(Format.number(viewModel.settings.speed)) м/с"
            )
            .font(Typography.caption)
        }
        .foregroundStyle(Theme.onAccent)
        .padding(Metrics.spacingL)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.route, in: .rect(cornerRadius: Metrics.radiusL))
        .accessibilityElement(children: .combine)
    }

    private func lengths(_ plan: RoutePlan) -> some View {
        let longest = [plan.naive, plan.serpentine, plan.nearestNeighbor, plan.twoOpt].map(\.steps).max() ?? 1
        return VStack(alignment: .leading, spacing: Metrics.spacingM) {
            Text("Длина маршрута")
                .font(Typography.headline)
                .foregroundStyle(Theme.textPrimary)
            length("По порядку заказа", plan.naive, longest: longest, color: Theme.textSecondary)
            length("Простая змейка", plan.serpentine, longest: longest, color: Theme.textSecondary)
            ForEach(RouteAlgorithm.allCases.reversed(), id: \.self) { algorithm in
                length(algorithm.title, plan.route(for: algorithm), longest: longest, color: Theme.route)
            }
            Text("Змейка проходит нужные проходы насквозь, без среднего. Более гибкая змейка может быть короче.")
                .font(Typography.caption)
                .foregroundStyle(Theme.textSecondary)
        }
        .card()
    }

    private func length(_ title: String, _ route: Route, longest: Int, color: Color) -> some View {
        VStack(spacing: Metrics.spacingS) {
            ValueRow(
                title: title,
                value: "\(Format.meters(viewModel.meters(route))) · \(Format.clock(viewModel.seconds(route)))"
            )
            Bar(fraction: Double(route.steps) / Double(max(longest, 1)), color: color, height: Metrics.resultBar)
        }
    }

    private func check(_ bruteForce: BruteForceResult, plan: RoutePlan, route: Route) -> some View {
        let isBest = plan.isProvenBest(route)
        let variants = Format.count(bruteForce.checkedCount, "вариант", "варианта", "вариантов")
        return Label {
            VStack(alignment: .leading, spacing: Metrics.spacingXS) {
                Text(isBest ? "Лучше этого порядка нет" : "Можно ещё короче")
                    .font(Typography.headline)
                    .foregroundStyle(Theme.textPrimary)
                Text(
                    isBest
                        ? "Проверено полным перебором: \(variants)"
                        : "Полный перебор (\(variants)) нашёл путь \(Format.meters(viewModel.meters(bruteForce.route)))"
                )
                .font(Typography.caption)
                .foregroundStyle(Theme.textSecondary)
            }
        } icon: {
            Image(systemName: isBest ? "checkmark.circle.fill" : "info.circle.fill")
                .foregroundStyle(isBest ? Theme.collected : Theme.route)
        }
        .card()
        .accessibilityElement(children: .combine)
    }

    private var shift: some View {
        VStack(alignment: .leading, spacing: Metrics.spacingXS) {
            Text("Если все заказы за смену такие же")
                .font(Typography.caption)
                .foregroundStyle(Theme.textSecondary)
            Text(
                "\(Format.distance(viewModel.savedMeters * Self.ordersPerShift)) "
                    + "меньше на \(Format.number(Self.ordersPerShift)) заказов"
            )
            .font(Typography.headline)
            .foregroundStyle(Theme.textPrimary)
        }
        .card()
        .accessibilityElement(children: .combine)
    }

    private var shareText: String {
        guard let naive = viewModel.naiveRoute, let route = viewModel.optimalRoute else { return "" }
        return "\(AppInfo.displayName): маршрут сборки \(Format.meters(viewModel.meters(route))) "
            + "вместо \(Format.meters(viewModel.meters(naive))), \(Format.savings(viewModel.savingsPercent))"
    }
}
