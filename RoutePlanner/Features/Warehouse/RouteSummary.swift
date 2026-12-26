import SwiftUI

struct OrderSummary: View {
    let viewModel: PickingViewModel
    let route: Route

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.spacingM) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    order
                    Spacer(minLength: Metrics.spacingM)
                    length(.trailing)
                }
                VStack(alignment: .leading, spacing: Metrics.spacingM) {
                    order
                    length(.leading)
                }
            }
            Label {
                Text(hint).foregroundStyle(Theme.textPrimary)
            } icon: {
                Image(systemName: "exclamationmark.circle").foregroundStyle(Theme.warning)
            }
            .font(Typography.caption)
            .padding(Metrics.spacingM)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surfaceSecondary, in: .rect(cornerRadius: Metrics.radiusS))
        }
        .card()
    }

    private var order: some View {
        VStack(alignment: .leading) {
            Text("Заказ \(String(viewModel.order.number))")
                .font(Typography.title)
                .foregroundStyle(Theme.textPrimary)
            Text(
                Format.count(viewModel.order.items.count, "товар", "товара", "товаров")
                    + " · \(viewModel.order.unitCount) шт"
            )
            .font(Typography.caption)
            .foregroundStyle(Theme.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func length(_ alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment) {
            Text(Format.meters(viewModel.meters(route)))
                .font(Typography.metric)
                .foregroundStyle(Theme.textPrimary)
            Text("≈ \(Format.duration(viewModel.seconds(route))) пешком")
                .font(Typography.caption)
                .foregroundStyle(Theme.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var hint: String {
        if viewModel.savedMeters == 0 { return "Порядок в заказе уже удачный" }
        let trips = route.tripsToTheBack
        guard trips > 1 else { return "Товары в заказе идут не по пути" }
        return "Маршрут \(Format.count(trips, "раз", "раза", "раз")) уходит вглубь склада и возвращается"
    }
}

struct OptimizedSummary: View {
    let viewModel: PickingViewModel
    let plan: RoutePlan
    let optimalRoute: Route

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.spacingM) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Metrics.spacingM) {
                    savings
                    comparison
                }
                VStack(alignment: .leading) {
                    savings
                    comparison
                }
            }
            .accessibilityElement(children: .combine)
            Divider().overlay(Theme.separator)
            ValueRow(title: "По заказу", value: Format.meters(viewModel.meters(plan.naive)))
            ForEach(RouteAlgorithm.allCases.reversed(), id: \.self) { algorithm in
                let route = plan.route(for: algorithm)
                ValueRow(
                    title: plan.isProvenBest(route) ? "\(algorithm.title), проверено перебором" : algorithm.title,
                    value: Format.meters(viewModel.meters(route)),
                    valueColor: algorithm == viewModel.settings.algorithm ? Theme.route : Theme.textPrimary
                )
            }
        }
        .card()
    }

    private var savings: some View {
        Text(Format.savings(viewModel.savingsPercent))
            .font(Typography.savings)
            .foregroundStyle(Theme.route)
    }

    private var comparison: some View {
        VStack(alignment: .leading) {
            Text(
                viewModel.savedMeters > 0
                    ? "на \(Format.meters(viewModel.savedMeters)) короче"
                    : "короче не получилось"
            )
            .font(Typography.headline)
            .foregroundStyle(Theme.textPrimary)
            Text("≈ \(Format.duration(viewModel.savedSeconds)) на заказе")
                .font(Typography.caption)
                .foregroundStyle(Theme.textSecondary)
        }
    }
}
