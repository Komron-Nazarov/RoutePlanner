import SwiftUI

struct PlanScreen: View {
    let viewModel: PickingViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            if let route = viewModel.route {
                VStack(alignment: .leading, spacing: Metrics.spacingL) {
                    PlanView(
                        route: route,
                        previousRoute: viewModel.naiveRoute,
                        currentStep: viewModel.isPicking ? viewModel.currentStep : nil,
                        status: viewModel.status
                    )
                    .card()
                    legend
                    if let item = viewModel.currentItem, let leg = viewModel.currentLeg {
                        nextCard(item, leg, total: viewModel.meters(route))
                    }
                }
                .padding(Metrics.spacingL)
                .readableWidth()
            }
        }
        .navigationTitle("План склада")
        .screenBackground()
        .bottomActions {
            Button("Вернуться к сборке") { dismiss() }
                .buttonStyle(FilledButtonStyle())
        }
    }

    private var legend: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Metrics.spacingL) { legendItems }
            VStack(alignment: .leading, spacing: Metrics.spacingS) { legendItems }
        }
        .font(Typography.caption)
        .foregroundStyle(Theme.textSecondary)
    }

    @ViewBuilder
    private var legendItems: some View {
        legendItem("Упаковка", symbol: "shippingbox.fill", color: Theme.route)
        legendItem("Собрано", symbol: "checkmark.circle.fill", color: Theme.collected)
        Label {
            Text("По заказу")
        } icon: {
            DashedLine()
                .stroke(Theme.planPreviousRoute, style: Metrics.legendDash)
                .frame(width: Metrics.legendLine, height: Metrics.spacingL)
        }
    }

    private func legendItem(_ title: String, symbol: String, color: Color) -> some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: symbol).foregroundStyle(color)
        }
    }

    private func nextCard(_ item: OrderItem, _ leg: Leg, total: Double) -> some View {
        VStack(alignment: .leading, spacing: Metrics.spacingS) {
            ValueRow(
                title: "Дальше",
                value: "\(Format.number(viewModel.walkedMeters)) / \(Format.meters(total))"
            )
            Text("\(item.product.address.description) · \(item.product.name)")
                .font(Typography.headline)
                .foregroundStyle(Theme.textPrimary)
            Text(PickText.direction(to: item, leg: leg, warehouse: viewModel.warehouse))
                .font(Typography.caption)
                .foregroundStyle(Theme.textSecondary)
        }
        .card()
        .accessibilityElement(children: .combine)
    }
}

private struct DashedLine: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        }
    }
}
