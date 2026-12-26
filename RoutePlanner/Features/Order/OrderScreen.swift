import SwiftUI

struct OrderScreen: View {
    let viewModel: PickingViewModel
    @Binding var path: [Screen]

    var body: some View {
        ScrollView {
            if let route = viewModel.route {
                VStack(alignment: .leading, spacing: Metrics.spacingM) {
                    if viewModel.isPicking {
                        Label("Сборка идёт, порядок зафиксирован", systemImage: "lock.fill")
                            .font(Typography.caption)
                            .foregroundStyle(Theme.textSecondary)
                    } else {
                        orderPicker
                    }
                    VStack(spacing: Metrics.spacingM) {
                        ForEach(Array(zip(route.items, route.legs).enumerated()), id: \.offset) { index, step in
                            OrderRow(
                                number: index + 1,
                                item: step.0,
                                distance: viewModel.warehouse.meters(step.1.steps),
                                status: viewModel.status(ofStep: index)
                            )
                            Divider().overlay(Theme.separator)
                        }
                        returnRow(route)
                    }
                    .card()
                }
                .padding(.horizontal, Metrics.spacingL)
                .readableWidth()
            }
        }
        .screenBackground()
        .navigationTitle("Заказ \(String(viewModel.order.number))")
        .bottomActions {
            Button(PickText.mainAction(viewModel)) {
                viewModel.startPicking()
                path = [.picking]
            }
            .buttonStyle(FilledButtonStyle())
        }
    }

    private var orderPicker: some View {
        Picker("Порядок товаров", selection: Binding(
            get: { viewModel.usesOptimalOrder },
            set: { viewModel.useOptimalOrder($0) }
        )) {
            Text("Оптимальный").tag(true)
            Text("По заказу").tag(false)
        }
        .pickerStyle(.segmented)
        .controlSize(.large)
    }

    private func returnRow(_ route: Route) -> some View {
        let back = viewModel.warehouse.meters(route.legs.last?.steps ?? 0)
        return VStack(spacing: Metrics.spacingS) {
            ValueRow(title: "Возврат на упаковку", value: "+\(Format.meters(back))")
            ValueRow(title: "Итого", value: Format.meters(viewModel.meters(route)))
        }
    }
}

private struct OrderRow: View {
    let number: Int
    let item: OrderItem
    let distance: Double
    let status: StepStatus

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: Metrics.spacingM) {
            NumberedTile(number: number, product: item.product, status: status)
                // Leaves room for the name when the text is very large.
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            details {
                VStack(alignment: .leading, spacing: Metrics.spacingXS) {
                    Text(item.product.name)
                        .font(Typography.headline)
                        .foregroundStyle(isDone ? Theme.textSecondary : Theme.textPrimary)
                    Text("\(item.product.address.description) · полка \(item.product.shelf) · \(item.quantity) шт")
                        .font(Typography.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: isLargeText ? .leading : .trailing, spacing: Metrics.spacingXS) {
                    Text("+\(Format.meters(distance))")
                        .font(Typography.captionStrong.monospacedDigit())
                        .foregroundStyle(Theme.textPrimary)
                    if let statusTitle {
                        Text(statusTitle.text)
                            .font(Typography.captionStrong)
                            .foregroundStyle(statusTitle.color)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "Шаг \(number). \(item.product.name), ячейка \(item.product.address), полка \(item.product.shelf), "
                + "\(Format.count(item.quantity, "штука", "штуки", "штук")), \(Format.meters(distance)) пути"
        )
        .accessibilityValue(statusTitle?.text ?? "")
    }

    private var isLargeText: Bool { dynamicTypeSize.isAccessibilitySize }

    private var details: AnyLayout {
        isLargeText
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Metrics.spacingXS))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Metrics.spacingM))
    }

    private var isDone: Bool { status == .collected || status == .skipped }

    private var statusTitle: (text: String, color: Color)? {
        switch status {
        case .pending: nil
        case .current: ("следующий", Theme.route)
        case .collected: ("собрано", Theme.collected)
        case .skipped: ("пропущено", Theme.textSecondary)
        }
    }
}

private struct NumberedTile: View {
    let number: Int
    let product: Product
    let status: StepStatus

    @ScaledMetric private var badgeSize = Metrics.stepBadge

    var body: some View {
        ProductTile(product: product)
            .overlay(alignment: .topLeading) {
                StepBadge(
                    number: number,
                    status: status,
                    size: badgeSize,
                    font: Typography.badge,
                    isHighlighted: false
                )
                .offset(x: Metrics.stepBadgeOffset, y: Metrics.stepBadgeOffset)
            }
    }
}
